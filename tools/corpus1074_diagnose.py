#!/usr/bin/env python3
"""Diagnostic variant screen, not repair acceptance."""
from pathlib import Path
import os,subprocess,json,hashlib
root=Path.cwd();out=root/'native-diagnosis';out.mkdir()
original=(root/'before/corpus/1074_a_landed_return_value_is_not_kept.rb').read_text()
a=original.index('last = nil');b=original.index('# the values themselves')
head,tail=original[:a],original[b:]
loop='''%i[r2 r1 r2 r3 r2].each do |m|
  send(m)
  GC.start
  x = [1].map(&:to_s)
  GC.start
end
'''
count='last = ObjectSpace.each_object(Mark1074).count\np last < 1500\n\n'
variants={'original':original,'after':(root/'corpus/1074_a_landed_return_value_is_not_kept.rb').read_text(),
 'after_extra_gc':head+loop+'GC.start\n'+count+tail,
 'after_gc3':head+loop+'3.times { GC.start }\n'+count+tail,
 'method':head+'def produce1074\n'+loop+'nil\nend\nproduce1074\nGC.start\n'+count+tail,
 'fiber':head+'Fiber.new do\n'+loop+'nil\nend.resume\nGC.start\n'+count+tail,
 'thread':head+'Thread.new do\n'+loop+'nil\nend.join\nGC.start\n'+count+tail,
 'top':head+''.join(m+'\nGC.start\nx = [1].map(&:to_s)\nGC.start\n' for m in ['r2','r1','r2','r3','r2'])+count+tail,
 'top_extra_gc':head+''.join(m+'\nGC.start\nx = [1].map(&:to_s)\nGC.start\n' for m in ['r2','r1','r2','r3','r2'])+'GC.start\n'+count+tail}
for k,s in list(variants.items()):variants[k+'_count']=s.replace('p last < 1500','p last, last < 1500')
rows=[]
private=Path(os.environ['RUNNER_TEMP'])/'corpus1074/environment';private.mkdir(parents=True)
base=dict(PATH=os.environ['PATH'],HOME=str(private),TMPDIR=str(private),LANG='C.UTF-8',LC_ALL='C.UTF-8')
assert hashlib.sha256((root/'before/mere-ruby').read_bytes()).hexdigest() == '0c3825b08f8f4ee89cda4245a540a2d9cedbaaea9c676b7bc442418d3024fb85'
with (out/'trials.jsonl').open('w') as log:
 for name,source in variants.items():
  path=out/(name+'.rb');path.write_text(source)
  (root/'corpus/1074_a_landed_return_value_is_not_kept.rb').write_text(source)
  for engine in ['evaluator','vm']:
   for off in [False,True]:
    env=base.copy()
    if engine=='vm':env['MERE_RUBY_VM']='1'
    if off:env['MERE_RUBY_NO_HASH_INDEX']='1'
    r=subprocess.run(['./mere-ruby','corpus/1074_a_landed_return_value_is_not_kept.rb'],env=env,capture_output=True,text=True,timeout=30)
    row=dict(variant=name,engine=engine,index='off' if off else 'on',exit=r.returncode,stdout=r.stdout,stderr=r.stderr);rows.append(row);log.write(json.dumps(row)+'\n');log.flush();print(json.dumps(row),flush=True)
 for name in ['original','after','after_extra_gc','top_extra_gc']:
  path=out/(name+'.rb')
  (root/'corpus/1074_a_landed_return_value_is_not_kept.rb').write_text(path.read_text())
  for bit in [1,2,4]:
   for vm in [False,True]:
    env=base.copy();env['MERE_RUBY_GC_DBG']=str(bit);env['MERE_RUBY_NO_HASH_INDEX']='1'
    if vm:env['MERE_RUBY_VM']='1'
    r=subprocess.run(['./mere-ruby','corpus/1074_a_landed_return_value_is_not_kept.rb'],env=env,capture_output=True,text=True,timeout=30)
    row=dict(variant=name,dbg=bit,vm=vm,exit=r.returncode,stdout=r.stdout,stderr=r.stderr);rows.append(row);log.write(json.dumps(row)+'\n');log.flush();print(json.dumps(row),flush=True)
(out/'summary.json').write_text(json.dumps(dict(binary_sha256=hashlib.sha256((root/'before/mere-ruby').read_bytes()).hexdigest(),rows=rows),indent=2))
(root/'corpus/1074_a_landed_return_value_is_not_kept.rb').write_text(variants['after'])
# A diagnostic screen must not be mistaken for successful repair acceptance.
raise SystemExit(1)
