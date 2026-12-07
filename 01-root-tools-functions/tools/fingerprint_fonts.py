#!/usr/bin/env python3
"""Rename tree-shaken icon fonts in build/web by content hash.

Hosting serves fonts as immutable for a year, and Flutter tree-shakes icon
fonts per build. Without a new URL, returning visitors keep an old font that
lacks newly used glyphs and render blank icons.
"""
import hashlib
import json
import os
import sys

root = sys.argv[1] if len(sys.argv) > 1 else 'build/web'
assets = os.path.join(root, 'assets')
manifest_path = os.path.join(assets, 'FontManifest.json')

with open(manifest_path) as f:
    manifest = json.load(f)

for family in manifest:
    for font in family['fonts']:
        rel = font['asset']
        path = os.path.join(assets, rel)
        if not os.path.exists(path):
            continue
        with open(path, 'rb') as f:
            digest = hashlib.sha256(f.read()).hexdigest()[:10]
        base, ext = os.path.splitext(rel)
        if base.endswith('.' + digest):
            continue
        new_rel = f'{base}.{digest}{ext}'
        os.replace(path, os.path.join(assets, new_rel))
        font['asset'] = new_rel
        print(f'{rel} -> {new_rel}')

with open(manifest_path, 'w') as f:
    json.dump(manifest, f, separators=(',', ':'))
