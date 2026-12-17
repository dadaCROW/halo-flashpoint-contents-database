#!/usr/bin/env python3
"""Build the two download bundles the Contents Database loader reads.

raw_entries/bundle_menus.txt  - every entry except Models
raw_entries/bundle_models.txt - Models entries
Format: "HFBUNDLE 1" line, then for each entry
  "\n@@HFENTRY@@|<category>|<key>\n" + exact entry text, ending with "\n@@HFEND@@\n".
Run after changing any raw_entries file (the GitHub Action does this on push).
"""
import json, os
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'raw_entries')
idx = json.load(open(os.path.join(ROOT, 'index.json'), encoding='utf-8'))
out = {'menus': [], 'models': []}
for e in idx['entries']:
    t = open(os.path.join(ROOT, e['file']), encoding='utf-8', newline='').read()
    assert '@@HFENTRY@@' not in t and '@@HFEND@@' not in t, e['file']
    out['models' if e['category'] == 'Models' else 'menus'].append(f"\n@@HFENTRY@@|{e['category']}|{e['key']}\n{t}")
for name, parts in out.items():
    with open(os.path.join(ROOT, f'bundle_{name}.txt'), 'w', encoding='utf-8', newline='') as f:
        f.write('HFBUNDLE 1' + ''.join(parts) + '\n@@HFEND@@\n')
    print(name, len(parts))
