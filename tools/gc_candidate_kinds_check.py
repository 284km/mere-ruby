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
interval_reader = fiber[fiber.index('let fb_stack_wm_iv ='):fiber.index('let fb_stack_wm =')]
direct_reader = fiber[fiber.index('let fb_stack_wm ='):fiber.index('// abandoning a fiber')]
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
reader_context = """let fb_cur = fn (u: unit) -> 0;
let fb_stack_lohi = fn (i: int) -> (0, 1);
let fb_stack_depths = fn (i: int) -> fn f -> f 0;
// The frame has never recorded either watermark. Reject a wrong default
// before the direct reader can attempt a 2^48-element interval walk.
let fb_wm_get = fn (b: int) -> fn (dflt: int) ->
  if b % 4 == 1 && dflt != arr_handle_base
  then fail "Array watermark reader used Object base" else dflt;
let fb_wm_now = fn (k: int) -> fb_wm_base k + (if k == 1 then 2 else 0);
let fb_cw_get = fn (c: int) -> fn (dflt: int) -> dflt;
let scope_ids = vec_new ();
let _ = vec_push scope_ids 0;
"""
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
let intervals = vec_new ();
let _ = fb_stack_wm_iv 0 (fn (k: int) -> fn (lo: int) -> fn (up: int) ->
  let _ = require (k == 1 && lo == arr_handle_base && up == arr_handle_base + 2) "incorrect unset Array interval" in
  vec_push intervals k);
let _ = require (vec_len intervals == 1) "missing running Array interval";
let ids = vec_new ();
let _ = fb_stack_wm 0 (fn (k: int) -> fn (n: int) ->
  let _ = require (k == 1 && n >= arr_handle_base && n < arr_handle_base + 2) "incorrect unset Array id" in
  vec_push ids n);
let _ = require (vec_len ids == 2) "missing running Array ids";
// An unwritten suspended frame has no allocation interval to enumerate.
let _ = fb_stack_wm_iv 1 (fn (k: int) -> fn (lo: int) -> fn (up: int) -> require false "unexpected suspended interval");
let _ = fb_stack_wm 1 (fn (k: int) -> fn (n: int) -> require false "unexpected suspended id");
let _ = print "candidate kinds and both unset-watermark readers preserve their domains";
0
'''
def fixture(interval, direct):
    return (constants + '\n' + prefix + allocate + watermark_base + reader_context
            + interval + direct + watermark + candidate + checks)


source = fixture(interval_reader, direct_reader)
old_default = 'fb_wm_get b handle_base'
current_default = 'fb_wm_get b (fb_wm_base k)'
assert current_default in interval_reader and current_default in direct_reader
controls = [
    ('fixed', source, None),
    ('overlap', source.replace(
        re.search(r'^let arr_handle_base = .*;$', constants, re.M).group(),
        'let arr_handle_base = handle_base;'), 'object candidate rooted an unrelated array'),
    ('interval-old-base', fixture(interval_reader.replace(current_default, old_default), direct_reader),
     'Array watermark reader used Object base'),
    ('direct-old-base', fixture(interval_reader, direct_reader.replace(current_default, old_default)),
     'Array watermark reader used Object base'),
]
for label, text, expected_error in controls:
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
    if expected_error is None:
        assert (result.returncode == 0 and not result.stderr
                and result.stdout == "candidate kinds and both unset-watermark readers preserve their domains\n0\n"), result
    else:
        assert result.returncode != 0 and expected_error in result.stderr, result
    print(label, 'control passed', flush=True)
