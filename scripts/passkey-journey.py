"""K2. One in-memory event record for the SDK adapters. No credential values."""
from pathlib import Path
import re
import sys

# Each step gives the expected cumulative challenge, picker and verifier
# calls, service and picker cancellations, active count, and terminal events.
start = [('begin', '100001-')]
picker = start + [('challenge', '110001-')]
verify = picker + [('assertion', '111001-')]
paths = [
    [('noDomain', '000000U')], [('noIdentity', '000000U')], [('noService', '000000U')],
    [('wrongIdentity', '000000U')],
    picker + [('challenge', '110001-'), ('assertion', '111001-'), ('assertion', '111001-'),
              ('accept', '111000S'), ('accept', '111000S')],
    [('sync', '110001-'), ('assertion', '111000S'), ('accept', '111000S')],
    start + [('failure', '100000E')], start + [('wrongDomain', '100000E')],
    picker + [('dismiss', '110000C')], picker + [('unavailable', '110000U')],
    picker + [('error', '110000E')], picker + [('malformed', '110000E')],
    verify + [('reject', '111000E')], verify + [('offline', '111000E')],
    verify + [('cancel', '111100C'), ('begin', '211101C'), ('challenge', '221101C'),
              ('assertion', '222101C'), ('oldAccept', '222101C'), ('reject', '222100CE'),
              ('oldAccept', '222100CE'), ('reject', '222100CE')],
    [('noTestAccount', '000000U')],
]
for pending, late, totals in [(start, 'challenge', '100100'), (picker, 'assertion', '110110'),
                              (verify, 'accept', '111100')]:
    for stop in ['cancel', 'close', 'inherit']:
        result = totals + ('C' if stop == 'cancel' else '-')
        paths.append(pending + [(stop, result), (late, result)])


def outcomes():
    # Derive the population from both public definitions, including any
    # unfamiliar declarations rather than filtering by known names.
    ios = Path('platforms/ios/Passkey.h').read_text()
    java = Path('platforms/android/app/src/main/java/lab/fluxion/basis/Passkey.java').read_text()
    for source, pattern, prefix in [
            (ios, r'NS_ENUM\(NSInteger, BasisPasskeyResult\)\s*\{([^{}]+)\}', 'BasisPasskey'),
            (java, r'enum Result\s*\{([^{}]+)\}', '')]:
        definitions = re.findall(pattern, source)
        if len(definitions) != 1:
            sys.exit('Missing or ambiguous Passkey result type')
        names = [name.strip() for name in definitions[0].split(',')]
        if not all(name.startswith(prefix) for name in names):
            sys.exit('Unknown Passkey result declaration')
        values = [name[len(prefix):].upper() for name in names]
        if sorted(values) != ['CANCELLED', 'ERROR', 'SUCCESS', 'UNAVAILABLE']:
            sys.exit(f'Unknown Passkey results {values}')


def compare(filename):
    observed = [line.strip() for line in Path(filename).read_text().splitlines() if line.startswith('Passkey ')]
    expected = [f'Passkey path={index} step={step} op={op} counts={counts}'
                for index, path in enumerate(paths) for step, (op, counts) in enumerate(path)]
    for i, line in enumerate(expected):
        if i >= len(observed) or observed[i] != line:
            sys.exit(f'Passkey mismatch at {line}, observed {observed[i:i+1]}')
    if len(expected) != len(observed):
        sys.exit('Unexpected Passkey record')
    print(f'Passkey paths={len(paths)} passed={len(expected)} failed=0 unknown=0')


if __name__ == '__main__':
    outcomes()
    if sys.argv[1] == 'check':
        compare(sys.argv[2])
    else:
        records = [' '.join(op for op, _ in path) for path in paths]
        counts = [' '.join(snapshot for _, snapshot in path) for path in paths]
        tables = [('Paths', records), ('Counts', counts)]
        if sys.argv[1] != 'ios':
            with Path(sys.argv[1]).open('w') as target:
                print('package lab.fluxion.basis;\nfinal class PasskeyJourney {', file=target)
                for name, rows in tables:
                    print('    static final String[] ' + name.upper() + ' = {', file=target)
                    for row in rows:
                        print(f'        "{row}",', file=target)
                    print('    };', file=target)
                print('}', file=target)
        for name, rows in tables:
            print('static NSString *const passkey' + name + '[] = {')
            for row in rows:
                print(f'    @"{row}",')
            print('};')
