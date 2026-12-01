#!/usr/bin/env python3
"""Exercise production allocation/marking with an untyped stack candidate."""
import argparse
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--compiler', type=Path, required=True)
p.add_argument('--output', type=Path, required=True)
a = p.parse_args()
out = a.output.resolve()
out.mkdir(parents=True, exist_ok=False)
state = (ROOT / 'm_state.mere').read_text()
main = (ROOT / 'main.mere').read_text()
fiber = (ROOT / 'm_fiber.mere').read_text()
watermark_base = fiber[fiber.index('let fb_wm_base ='):fiber.index('let fb_wm_now =')]
constants = '\n'.join(re.findall(r'^let (?:arr_)?handle_base = .*;$', state, re.M))
allocate = state[state.index('let arr_new ='):state.index('// Only the method-metadata cache')]
watermark = main[main.index('let gc_mark_wm ='):main.index('// A conservative interval')]
candidate = main[main.index('let gc_mark_cand ='):main.index('// every handle there is')]
prefix = '''type Val = VObj of int | VArr of int | VStr of int | VHsh of int | VProc of int | VBind of int | VNil;
let obj_cls = map_new ();
let arr_ctr = map_new ();
let arr_store = map_new ();
let hash_store = map_new ();
let _ = map_set hash_store 0 VNil;
let _ = map_delete hash_store 0;
let bind_store = map_new ();
let _ = map_set bind_store "" VNil;
let _ = map_delete bind_store "";
let atr_on = vec_new ();
let _ = vec_push atr_on 0;
let atr_note = fn (k: str) -> ();
let gc_str_present = fn (n: int) -> false;
let proc_next = fn (u: unit) -> handle_base;
let gc_mark_val = fn live -> fn (v: Val) ->
  match v with
  | VObj n -> map_set live (n * 8) 1
  | VArr n -> map_set live (n * 8 + 2) 1
  | VStr n -> map_set live (n * 8 + 1) 1
  | VHsh n -> map_set live (n * 8 + 3) 1
  | VProc n -> map_set live (n * 8 + 4) 1
  | VBind n -> map_set live (n * 8 + 5) 1
  | VNil -> ();
'''
checks = '''let require = fn (ok: bool) -> fn (message: str) -> if ok then () else fail message;
let array = arr_new Nil;
let array_id = match array with VArr n -> n | _ -> 0;
let _ = require (fb_wm_base 1 == array_id) "initial Array watermark crossed handle domains";
let _ = require (fb_wm_base 0 == handle_base && fb_wm_base 2 == handle_base && fb_wm_base 3 == handle_base) "non-Array watermark changed";
let _ = map_set obj_cls handle_base "Mark";
let live = map_new ();
let _ = gc_mark_cand live handle_base;
let _ = require (map_has live (handle_base * 8)) "object candidate was lost";
let _ = require (not (map_has live (array_id * 8 + 2))) "object candidate rooted an unrelated array";
let _ = gc_mark_cand live array_id;
let _ = require (map_has live (array_id * 8 + 2)) "array candidate was lost";
let _ = require (map_len live == 2) "unexpected conservative roots";
let _ = print "untyped object and array candidates retain only their own kind";
0
'''
source = constants + '\n' + prefix + allocate + watermark_base + watermark + candidate + checks
for label, text in [('fixed', source), ('overlap', source.replace(
        re.search(r'^let arr_handle_base = .*;$', constants, re.M).group(),
        'let arr_handle_base = handle_base;'))]:
    mere = out / (label + '.mere')
    c = out / (label + '.c')
    binary = out / label
    mere.write_text(text)
    with c.open('w') as stream:
        subprocess.run([str(a.compiler.resolve()), '-c', str(mere)], stdout=stream, check=True)
    subprocess.run(['clang', '-O2', str(c), '-pthread', '-lm', '-o', str(binary)], check=True)
    result = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
    (out / (label + '.stdout')).write_text(result.stdout)
    (out / (label + '.stderr')).write_text(result.stderr)
    if label == 'fixed':
        assert result.returncode == 0 and not result.stderr, result
    else:
        assert result.returncode != 0 and 'object candidate rooted an unrelated array' in result.stderr, result
    print(label, 'control passed', flush=True)
