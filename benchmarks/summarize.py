"""Validate routing CSVs and compare warm first-dispatch times, one task at a time."""
import argparse
import csv
import json
from collections import defaultdict
from pathlib import Path
from statistics import median

HEADER = 'project task provider delay_ms trial elapsed_us planner_calls ok'.split()
TASKS = ('color', 'title', 'star', 'rename', 'background', 'favorite')


PLAYER = tuple(item['name'] for item in json.loads(
    Path(__file__).with_name("player.json").read_text())['cases'])


def load(path):
    groups = defaultdict(dict)
    with path.open(encoding='utf-8-sig', newline='') as stream:
        rows = csv.reader(stream, strict=True)
        if next(rows, []) != HEADER:
            raise ValueError(f'{path}: wrong header')
        for line, row in enumerate(rows, 2):
            try:
                project, task, provider, delay, trial, elapsed, calls, ok = row
                delay, trial, calls = int(delay), int(trial), int(calls)
                if project not in ('openskydive', 'freefall') or provider not in ('scripted', 'qwen'):
                    raise ValueError('unknown project or provider')
                if ok not in ('true', 'false') or calls not in (0, 1):
                    raise ValueError('invalid success flag or planner call count')
                if ok == 'true':
                    elapsed = int(elapsed)
                    if elapsed < 0:
                        raise ValueError('negative elapsed time')
                elif elapsed:
                    raise ValueError('failed dispatch must have blank elapsed_us')
                else:
                    elapsed = None
                run = groups[project, provider]
                if (delay, task, trial) in run:
                    raise ValueError('duplicate cell/trial')
                run[delay, task, trial] = elapsed, calls
            except ValueError as exc:
                raise ValueError(f'{path}:{line}: {exc}') from exc
    if not groups:
        raise ValueError(f'{path}: no samples')
    for (project, provider), run in groups.items():
        name = f'{path.name}:{project}/{provider}'
        tasks, delays, count = (TASKS, [0], 10) if provider == 'qwen' else (TASKS[:3], [0, 100], 30)
        if provider == 'qwen' and any(t in PLAYER for _, t, _ in run):
            tasks = PLAYER
        cells = [(d, t) for d in delays for t in tasks]
        required = {(d, t, i) for d, t in cells for i in range(1, count + 1)}
        if required != run.keys():
            missing = len(required - run.keys())
            extra = len(run.keys() - required)
            raise ValueError(f'{name}: {missing} missing or {extra} unexpected trials')
        yield name, cells, count, run


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('csv', nargs='+', type=Path)
    args = parser.parse_args()
    try:
        runs = [run for path in args.csv for run in load(path)]
    except (OSError, ValueError, csv.Error) as exc:
        parser.error(str(exc))
    for name, cells, count, run in runs:
        print(f'\n{name}')
        print(f'{"task":<12} {"delay_ms":>8} {"correct":>9} {"calls":>6} {"median_ms":>12}')
        passed = 0
        for delay, task in cells:
            samples = [run[delay, task, i] for i in range(1, count + 1)]
            elapsed = [us for us, _ in samples if us is not None]
            calls = sum(n for _, n in samples)
            timing = f'{median(elapsed) / 1000:.4f}' if elapsed else '—'
            passed += len(elapsed)
            score = f'{len(elapsed)}/{count}'
            print(f'{task:<12} {delay:>8} {score:>9} {calls:>6} {timing:>12}')
        print(f'{passed}/{len(run)} correct across {len(cells)} cells. '
              'Medians include successful dispatches only.')


if __name__ == '__main__':
    main()
