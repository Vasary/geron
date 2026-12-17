#!/usr/bin/env python3
"""Embed the local Authentik theme in its GitOps brand blueprint."""

import base64
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKLOAD = ROOT / "workloads/authentik"
CSS = WORKLOAD / "media/theme.css"
BACKGROUND = WORKLOAD / "media/theme-background.jpg"
OUTPUT = WORKLOAD / "brand-blueprint.yaml"

css = CSS.read_text()
remote_background = "url(https://i.imgur.com/zMTDTxy.jpeg)"
if css.count(remote_background) != 1:
    raise SystemExit("Expected one theme background URL")

image = base64.b64encode(BACKGROUND.read_bytes()).decode("ascii")
css = css.replace(remote_background, f"url(data:image/jpeg;base64,{image})")

header = """apiVersion: v1
kind: ConfigMap
metadata:
  name: authentik-blueprint-brand
  namespace: authentik
  labels:
    app.kubernetes.io/name: authentik
    app.kubernetes.io/component: blueprint
    blueprints.goauthentik.io/instantiate: \"true\"
data:
  brand.yaml: |
    # yaml-language-server: $schema=https://goauthentik.io/blueprints/schema.json
    version: 1
    metadata:
      name: vasary-brand
      labels:
        blueprints.goauthentik.io/instantiate: \"true\"
    entries:
      - model: authentik_brands.brand
        state: present
        identifiers:
          domain: authentik-default
        attrs:
          branding_logo: /static/dist/assets/icons/icon_left_brand.svg
          attributes:
            settings:
              theme:
                base: dark
          branding_custom_css: |
"""

OUTPUT.write_text(
    header
    + "".join(
        ("            " + line.rstrip() if line.strip() else "") + "\n"
        for line in css.splitlines()
    )
)
