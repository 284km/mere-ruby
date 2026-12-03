#!/usr/bin/env python3
"""Bound lexer stack use in the single-threaded Wasm source copy.

The native lexer builds Cons(token, lex(rest)) on its large C stack. In Wasm
each recursive call also reserves the lexer's many locals. Collect one piece
at a time, preserving the original lexer and its nested interpolation calls.

tc_strip and number_nls_go below are REWRITTEN copies of m_parse.mere's own
(an accumulator instead of `Cons (x, f rest)`), so a change to either original
has to be carried into its copy here -- nothing else says so. When the
original number_nls_go stopped calling tc_number and tc_number was removed
(00145fd8), this copy kept calling it and the Wasm build stopped at "unbound
variable: tc_number" for days. Each
original's text is pinned by its SHA-256 below, and a different one stops here
naming the function, before the copy can silently disagree with it.
"""
from hashlib import sha256
from pathlib import Path
import sys

# The originals each copy below was written from: m_parse.mere's text from
# the first line to the end mark. When one changes, rewrite its copy to match,
# then record the new hash (the message prints it).
ORIGINALS = {
    'tc_strip': ('let rec tc_strip =', '\n// CRLF',
                 'f4c766e9e94299c9e384faa48610a00f30f17283cb669cd898119acfeacc7805'),
    'number_nls_go': ('let rec number_nls_go =', '\n// `eval(code',
                      '7a5d2ac2c31d948dfba604161bfaf47f8872e42fb32bc3a3c36cc7e24973042c'),
}

path = Path(sys.argv[1]) / 'm_parse.mere'
source = path.read_text()
for name, (first, end, pinned) in ORIGINALS.items():
    assert source.count(first) == 1, f'm_parse.mere has {source.count(first)} definitions of {name}'
    start = source.index(first)
    seen = sha256(source[start:source.index(end, start)].encode()).hexdigest()
    if seen != pinned:
        sys.exit(f'tools/wasm_lexer.py: m_parse.mere\'s {name} changed (sha256 {seen});\n'
                 f'  its Wasm copy here is out of date. Carry the change into the copy, then\n'
                 f'  record the new hash in ORIGINALS.')
anchor = 'let rec lex_go = fn (s: str) -> fn (i: int) ->\n'
assert source.count(anchor) == 1
wrapper = '''let wasm_lex_source = map_new ();
let wasm_lex_position = map_new ();
let rec wasm_lex_reverse = fn (xs: Tok list) -> fn (acc: Tok list) ->
  match xs with Nil -> acc | Cons (h, t) -> wasm_lex_reverse t (Cons (h, acc))
and lex_go = fn (s: str) -> fn (i: int) ->
  if map_has wasm_lex_source 0 && str_eq (map_get wasm_lex_source 0) s
     && i > map_get wasm_lex_position 0 then
    (let _ = map_set wasm_lex_position 1 i in (Nil : Tok list))
  else
    let had = map_has wasm_lex_source 0 in
    let old_s = (if had then map_get wasm_lex_source 0 else "") in
    let old_i = (if had then map_get wasm_lex_position 0 else 0) in
    let old_n = (if had then map_get wasm_lex_position 1 else 0 - 1) in
    let _ = map_set wasm_lex_source 0 s in
    let result = wasm_lex_collect s i (Nil : Tok list) in
    let _ = (if had then map_set wasm_lex_source 0 old_s else map_delete wasm_lex_source 0) in
    let _ = map_set wasm_lex_position 0 old_i in
    let _ = map_set wasm_lex_position 1 old_n in
    result
and wasm_lex_collect = fn (s: str) -> fn (i: int) -> fn (acc: Tok list) ->
  let _ = map_set wasm_lex_position 0 i in
  let _ = map_set wasm_lex_position 1 (0 - 1) in
  let piece = wasm_lex_piece s i in
  let acc = wasm_lex_reverse piece acc in
  let next = map_get wasm_lex_position 1 in
  if next < 0 then wasm_lex_reverse acc (Nil : Tok list)
  else wasm_lex_collect s next acc
and wasm_lex_piece = fn (s: str) -> fn (i: int) ->
'''
source = source.replace(anchor, wrapper)
start = source.index('let rec tc_strip =')
end = source.index('\n// CRLF', start)
source = source[:start] + '''let rec wasm_tc_strip = fn toks -> fn (t: int) -> fn (pend: int list) -> fn (acc: Tok list) ->
  match toks with
  | Nil -> wasm_lex_reverse acc Nil
  | Cons (TCont k, r) -> wasm_tc_strip r t (tc_rep k t pend) acc
  | Cons (TNL o, r) -> (let _ = tc_keep (str_of_int o) t pend in wasm_tc_strip r 0 Nil (Cons (TNL o, acc)))
  | Cons (TEOF, r) -> (let _ = tc_keep "eof" t pend in wasm_tc_strip r 0 Nil (Cons (TEOF, acc)))
  | Cons (x, r) -> wasm_tc_strip r (t + 1) pend (Cons (x, acc));
let tc_strip = fn toks -> fn (t: int) -> fn (pend: int list) -> wasm_tc_strip toks t pend Nil;
''' + source[end:]
start = source.index('let rec number_nls_go =')
end = source.index('\n// `eval(code', start)
source = source[:start] + '''let rec wasm_number_nls = fn (s: str) -> fn toks -> fn (off: int) -> fn (line: int) -> fn (acc: Tok list) ->
  match toks with
  | Nil -> wasm_lex_reverse acc Nil
  | Cons (TNL o, r) ->
    let ln = line + nl_count_to s off o 0 in
    let marker9 = (if map_len tc_off > 0 then tc_move (str_of_int o) ln else ln) in
    wasm_number_nls s r (if o > off then o else off) ln (Cons (TNL marker9, acc))
  | Cons (t, r) -> wasm_number_nls s r off line (Cons (t, acc));
let number_nls_go = fn (s: str) -> fn toks -> fn (off: int) -> fn (line: int) -> wasm_number_nls s toks off line Nil;
''' + source[end:]
path.write_text(source)
