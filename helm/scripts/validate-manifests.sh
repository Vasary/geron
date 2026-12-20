#!/usr/bin/env bash

set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

rendered_file="$work_dir/rendered.yaml"
: >"$rendered_file"

printf '%s\n' 'Rendering Kustomize directories...'
while IFS= read -r kustomization; do
  directory="${kustomization%/*}"

  if yq --exit-status '.kind == "Component"' "$kustomization" >/dev/null 2>&1; then
    printf 'Skipping component %s (validated by its consumers)\n' "$directory"
    continue
  fi

  printf 'Rendering %s\n' "$directory"
  kubectl kustomize "$directory" >>"$rendered_file"
  printf '%s\n' '---' >>"$rendered_file"
done < <(find helm -name kustomization.yaml -type f | sort)

printf '%s\n' 'Linting and rendering local Helm charts...'
while IFS= read -r chart_file; do
  chart_directory="${chart_file%/*}"
  release_name="$(basename "$chart_directory")"

  printf 'Rendering %s\n' "$chart_directory"
  helm lint "$chart_directory"
  helm template "$release_name" "$chart_directory" >>"$rendered_file"
  printf '%s\n' '---' >>"$rendered_file"
done < <(find helm -name Chart.yaml -type f | sort)

printf '%s\n' 'Rendering external Helm charts declared in Argo CD Applications...'
chart_number=0
while IFS= read -r application; do
  source_count="$(yq '(.spec.sources // [.spec.source]) | length' "$application")"

  for ((source_number = 0; source_number < source_count; source_number++)); do
    source_path="(.spec.sources // [.spec.source])[$source_number]"
    chart="$(yq -r "$source_path.chart // \"\"" "$application")"
    [[ -n "$chart" ]] || continue

    repository="$(yq -r "$source_path.repoURL" "$application")"
    version="$(yq -r "$source_path.targetRevision" "$application")"
    release_name="$(yq -r "$source_path.helm.releaseName // \"$chart\"" "$application")"
    namespace="$(yq -r '.spec.destination.namespace // "default"' "$application")"
    values_file="$work_dir/values-$chart_number.yaml"
    yq -r "$source_path.helm.values // \"{}\"" "$application" >"$values_file"

    printf 'Rendering %s %s from %s\n' "$chart" "$version" "$repository"
    if [[ "$repository" == ghcr.io/* ]]; then
      chart_reference="oci://$repository/$chart"
    else
      repository_name="application-$chart_number"
      helm repo add "$repository_name" "$repository" --force-update >/dev/null
      chart_reference="$repository_name/$chart"
    fi

    helm_options=()
    if [[ "$chart" == immich && "$version" == 0.13.4 ]]; then
      helm_options+=(--skip-schema-validation)
    fi

    helm template "$release_name" "$chart_reference" \
      --version "$version" \
      --namespace "$namespace" \
      --api-versions monitoring.coreos.com/v1 \
      "${helm_options[@]}" \
      --values "$values_file" >>"$rendered_file"
    printf '%s\n' '---' >>"$rendered_file"
    ((chart_number += 1))
  done
done < <(find helm/argocd/applications -name '*.yaml' ! -name kustomization.yaml -type f | sort)

printf '%s\n' 'Validating rendered Kubernetes resources...'
kubeconform \
  -ignore-missing-schemas \
  -strict \
  -summary \
  "$rendered_file"
