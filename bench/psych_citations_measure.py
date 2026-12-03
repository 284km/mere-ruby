#!/usr/bin/env python3
"""Serial, alternating macOS peak-resource comparison of Psych citations loads."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import statistics
import subprocess
import time


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--main', required=True, type=Path)
    parser.add_argument('--candidate', required=True, type=Path)
    parser.add_argument('--input', required=True, type=Path)
    parser.add_argument('--reference-output', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--count', type=int, default=65536)
    parser.add_argument('--seed', type=int, default=1)
    parser.add_argument('--timeout', type=float, default=7200)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    harness = Path(__file__).with_name('psych_citations.rb').resolve()
    reference = args.reference_output.read_bytes()
    roots = {name: getattr(args, name).resolve() for name in ('main', 'candidate')}
    manifest = {}
    for name, root in roots.items():
        if (root / '.build_mode').read_text().strip() != 'O2':
            raise RuntimeError(f'{name}: ordinary O2 build required')
        manifest[name] = {
            'revision': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip(),
            'binary_sha256': sha256(root / 'mere-ruby'),
            'parser_sha256': sha256(root / 'lib/psych_parser.rb'),
            'embedded_parser_sha256': sha256(root / 'm_psych_lib.mere'),
        }
    record = {'manifest': manifest, 'input_sha256': sha256(args.input),
              'harness_sha256': sha256(harness), 'count': args.count,
              'seed': args.seed, 'gc_tight': 1, 'timeout_seconds': args.timeout,
              'order': 'per engine: main, candidate; repeated three times',
              'samples': [], 'state': 'running'}

    def save():
        temporary = args.output / 'results.json.new'
        temporary.write_text(json.dumps(record, indent=2) + '\n')
        temporary.replace(args.output / 'results.json')

    save()
    for engine in ('evaluator', 'vm'):
        for repetition in range(1, 4):
            for revision, root in roots.items():
                if sha256(root / 'mere-ruby') != manifest[revision]['binary_sha256']:
                    raise RuntimeError('binary changed during comparison')
                label = f'{engine}-{repetition}-{revision}'
                environment = {k: v for k, v in os.environ.items() if not k.startswith('MERE_RUBY_')}
                environment['MERE_RUBY_GC_TIGHT'] = '1'
                if engine == 'vm':
                    environment['MERE_RUBY_VM'] = '1'
                command = ['/usr/bin/time', '-l', str(root / 'mere-ruby'), str(harness),
                           'unsafe_load', str(args.input.resolve()), str(args.count), f'--seed={args.seed}']
                record['current'] = label
                save()
                print(f'START {label}', flush=True)
                started = time.monotonic()
                timed_out = False
                with (args.output / f'{label}.stdout').open('wb') as stdout, (args.output / f'{label}.stderr').open('wb') as stderr:
                    process = subprocess.Popen(command, cwd=root, env=environment, stdout=stdout,
                                               stderr=stderr, start_new_session=True)
                    try:
                        process.wait(timeout=args.timeout)
                    except subprocess.TimeoutExpired:
                        timed_out = True
                        os.killpg(process.pid, signal.SIGKILL)
                        process.wait()
                elapsed = time.monotonic() - started
                report = (args.output / f'{label}.stderr').read_text()

                def metric(pattern):
                    match = re.search(pattern, report, re.MULTILINE)
                    return float(match[1]) if match else None

                sample = {'engine': engine, 'revision': revision, 'repetition': repetition,
                          'returncode': process.returncode, 'timed_out': timed_out,
                          'controller_wall_seconds': elapsed,
                          'wall_seconds': metric(r'^\s*([\d.]+) real\s'),
                          'load_seconds': metric(r'^unsafe_load_seconds=([\d.]+)'),
                          'instructions': metric(r'^\s*(\d+)\s+instructions retired\s*$'),
                          'peak_footprint_bytes': metric(r'^\s*(\d+)\s+peak memory footprint\s*$'),
                          'max_rss_bytes': metric(r'^\s*(\d+)\s+maximum resident set size\s*$'),
                          'checksum_matches_reference': (args.output / f'{label}.stdout').read_bytes() == reference}
                record['samples'].append(sample)
                save()
                print(f'FINISH {label} {json.dumps(sample)}', flush=True)
                if (process.returncode != 0 or timed_out or not sample['checksum_matches_reference']
                        or sample['peak_footprint_bytes'] is None
                        or sample['max_rss_bytes'] is None or sample['wall_seconds'] is None):
                    record['state'] = 'failed'
                    save()
                    raise RuntimeError(f'{label}: incomplete or invalid sample; inspect raw reports')
    for name, root in roots.items():
        if sha256(root / 'mere-ruby') != manifest[name]['binary_sha256']:
            raise RuntimeError('binary changed during comparison')
    record['medians'] = {}
    for engine in ('evaluator', 'vm'):
        record['medians'][engine] = {}
        for revision in roots:
            samples = [s for s in record['samples'] if s['engine'] == engine and s['revision'] == revision]
            record['medians'][engine][revision] = {
                key: statistics.median(s[key] for s in samples) if all(s[key] is not None for s in samples) else None
                for key in ('wall_seconds', 'load_seconds', 'instructions', 'peak_footprint_bytes', 'max_rss_bytes')}
    record['state'] = 'complete'
    del record['current']
    save()
    print(json.dumps(record['medians'], indent=2), flush=True)


if __name__ == '__main__':
    main()
