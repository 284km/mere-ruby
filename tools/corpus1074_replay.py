#!/usr/bin/env python3
"""Repeat the unchanged landed-flow lifetime corpus case on two ordinary O2 builds."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import time

CASE = Path('corpus/1074_a_landed_return_value_is_not_kept.rb')
CASE_SHA256 = dict(before='1370e3b38730e8a1ba600375c4eb1a11698ca8b069196be457ba95add420d6af',
                   after='1370e3b38730e8a1ba600375c4eb1a11698ca8b069196be457ba95add420d6af')


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('before', 'after', 'reference', 'output'):
        parser.add_argument('--' + name, type=Path, required=True)
    parser.add_argument('--before-runs', type=int, default=100)
    parser.add_argument('--after-runs', type=int, default=200)
    parser.add_argument('--engine', choices=('both', 'evaluator', 'vm'), default='both')
    args = parser.parse_args()
    engines = ('evaluator', 'vm') if args.engine == 'both' else (args.engine,)
    if min(args.before_runs, args.after_runs) < 1:
        parser.error('both repetition counts must be positive')
    sides = [('before', args.before.resolve(), args.before_runs),
             ('after', args.after.resolve(), args.after_runs)]
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    private = output / 'environment'
    private.mkdir()
    env = dict(PATH=os.environ.get('PATH', os.defpath), HOME=str(private),
               TMPDIR=str(private), LANG='C.UTF-8', LC_ALL='C.UTF-8')
    builds = {}
    for label, root, _ in sides:
        if digest(root / CASE) != CASE_SHA256[label]:
            parser.error('the original unchanged corpus input is required')
        if (root / '.build_mode').read_text().strip() != 'O2':
            parser.error('both binaries must be ordinary O2 builds')
        builds[label] = dict(binary_sha256=digest(root / 'mere-ruby'),
                             program_sha256=digest(root / CASE))
    (output / 'builds.json').write_text(json.dumps(dict(
        builds=builds, engines=engines, machine=platform.machine(),
        image_os=os.environ.get('ImageOS'), image_version=os.environ.get('ImageVersion')),
        indent=2) + '\n')
    references = [subprocess.run(
        [str(args.reference.resolve()), '-Eutf-8', str(root / CASE)],
        env=env, capture_output=True, check=True, timeout=30)
        for _, root, _ in sides]
    expected = references[0].stdout
    if any(r.stdout != expected or r.stderr for r in references):
        raise ValueError('both corpus variants must match the reference')
    if not expected.startswith(b'true\n'):
        raise ValueError('reference did not pass the original lifetime check')
    retained = b'false\n' + expected.split(b'\n', 1)[1]
    rows = []
    with (output / 'trials.jsonl').open('w') as log:
        for repetition in range(max(args.before_runs, args.after_runs)):
            for label, root, count in sides:
                if repetition >= count:
                    continue
                for engine in engines:
                    for index in ('on', 'off'):
                        child = env.copy()
                        if engine == 'vm':
                            child['MERE_RUBY_VM'] = '1'
                        if index == 'off':
                            child['MERE_RUBY_NO_HASH_INDEX'] = '1'
                        started = time.monotonic()
                        try:
                            result = subprocess.run(
                                ['./mere-ruby', str(CASE)], cwd=root, env=child,
                                capture_output=True, timeout=30)
                            stdout, stderr, status = result.stdout, result.stderr, result.returncode
                        except subprocess.TimeoutExpired as error:
                            stdout, stderr, status = error.stdout or b'', error.stderr or b'', None
                        row = dict(side=label, repetition=repetition + 1,
                                   engine=engine, index=index, exit=status,
                                   seconds=time.monotonic() - started,
                                   passed=status == 0 and stdout == expected and not stderr,
                                   valid=status == 0 and stdout in (expected, retained) and not stderr,
                                   stdout=stdout.decode(errors='replace'),
                                   stderr=stderr.decode(errors='replace'))
                        rows.append(row)
                        log.write(json.dumps(row) + '\n')
                        log.flush()
            if (repetition + 1) % 10 == 0:
                print(json.dumps(dict(repetitions=repetition + 1, trials=len(rows))), flush=True)
    summary = dict(builds=builds, engines=engines, machine=platform.machine(),
                   image_os=os.environ.get('ImageOS'),
                   image_version=os.environ.get('ImageVersion'), modes=[])
    for label, root, count in sides:
        if digest(root / 'mere-ruby') != builds[label]['binary_sha256']:
            raise ValueError('binary changed during replay')
        for engine in engines:
            for index in ('on', 'off'):
                selected = [r for r in rows if (r['side'], r['engine'], r['index'])
                            == (label, engine, index)]
                if len(selected) != count:
                    raise ValueError('incomplete replay')
                summary['modes'].append(dict(
                    side=label, engine=engine, index=index, runs=count,
                    failures=sum(not r['passed'] for r in selected),
                    invalid=sum(not r['valid'] for r in selected)))
    passed = all(r['valid'] and (r['side'] == 'before' or r['passed']) for r in rows)
    summary['accepted'] = passed
    (output / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(json.dumps(summary), flush=True)
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
