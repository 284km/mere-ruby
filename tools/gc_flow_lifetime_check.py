#!/usr/bin/env python3
"""Compare consumed and in-flight flow values on both engines, including GC stress."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--binary', type=Path, default=ROOT / 'mere-ruby')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--stress-trials', type=int, default=4)
    args = parser.parse_args()
    if args.stress_trials < 1:
        parser.error('--stress-trials must be positive')
    binary = args.binary.resolve(strict=True)
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    env = {k: v for k, v in os.environ.items() if not k.startswith('MERE_RUBY_')}
    reference = subprocess.run(
        ['sh', '-c', '. "$1/tools/ref_ruby.sh"; printf "%s" "$REF_RUBY_BIN"',
         'reference', str(ROOT)], env=env, cwd=ROOT, capture_output=True, check=True,
        text=True, timeout=30,
    ).stdout
    version, revision, platform = subprocess.run(
        [reference, '-e', 'puts RUBY_VERSION, RUBY_REVISION, RUBY_PLATFORM'],
        env=env, cwd=ROOT, capture_output=True, check=True, text=True, timeout=30,
    ).stdout.splitlines()
    cases = [ROOT / 'corpus' / name for name in (
        '1074_a_landed_return_value_is_not_kept.rb',
        '1166_gc_keeps_values_while_control_flow_unwinds.rb',
        '1200_gc_start_uses_ordinary_method_routing.rb',
    )]
    metadata = {
        'binary': str(binary),
        'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest(),
        'reference': reference,
        'reference_version': version,
        'reference_revision': revision,
        'reference_platform': platform,
        'stress_trials': args.stress_trials,
        'stress_periods': [20, 50],
        'inputs': {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in cases},
    }
    (output / 'metadata.json').write_text(json.dumps(metadata, indent=2) + '\n')
    count = 0
    with (output / 'runs.jsonl').open('w') as log:
        for source in cases:
            expected = subprocess.run([reference, str(source)], cwd=ROOT, env=env,
                                      capture_output=True, timeout=30, check=True)
            for vm in (False, True):
                for index in (True, False):
                    for stress in (0, 20, 50):
                        run_env = dict(env)
                        if vm:
                            run_env['MERE_RUBY_VM'] = '1'
                        if not index:
                            run_env['MERE_RUBY_NO_HASH_INDEX'] = '1'
                        if stress:
                            run_env['MERE_RUBY_GC_STRESS'] = str(stress)
                        trials = args.stress_trials if stress and source == cases[0] else 1
                        for trial in range(trials):
                            started = time.monotonic()
                            record = dict(input=source.name, vm=vm, hash_index=index,
                                          stress=stress, trial=trial)
                            try:
                                result = subprocess.run([str(binary), str(source)], cwd=ROOT,
                                                        env=run_env, capture_output=True, timeout=30)
                                record.update(status=result.returncode,
                                              stdout=result.stdout.decode(errors='replace'),
                                              stderr=result.stderr.decode(errors='replace'),
                                              passed=(result.returncode == expected.returncode
                                                      and result.stdout == expected.stdout
                                                      and result.stderr == expected.stderr))
                            except subprocess.TimeoutExpired as exc:
                                record.update(status='timeout', passed=False,
                                              stdout=(exc.stdout or b'').decode(errors='replace'),
                                              stderr=(exc.stderr or b'').decode(errors='replace'))
                            record['wall_seconds'] = time.monotonic() - started
                            log.write(json.dumps(record) + '\n')
                            log.flush()
                            if not record['passed']:
                                raise SystemExit('flow lifetime mismatch: ' + json.dumps(record))
                            count += 1
            print('flow lifetime:', source.name, 'matches in every mode', flush=True)
    print(f'flow lifetime: {count}/{count} process comparisons match', flush=True)


if __name__ == '__main__':
    main()
