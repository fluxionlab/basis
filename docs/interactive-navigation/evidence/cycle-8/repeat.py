"""Replay c7's independent publication and record probes on the current hosts."""
from pathlib import Path
import re
import subprocess

source = Path(__file__).parent.parent / 'cycle-7' / 'accept7-probes.md'
doc = source.read_text()
publication, negative = re.findall(r'^```bash\n(.*?)^```$', doc, re.M | re.S)
records, = re.findall(r'^```python\n(.*?)^```$', doc, re.M | re.S)
# The probe takes only measurement/release helpers from the roundtrip.
# The new static handle belongs to the N4 driver, unused in this fixture.
publication = publication.replace("-e '/^static int32_t first;/d'",
                                  "-e '/^static int32_t first;/d' -e '/^static int previous_instance;/d'")
for filename, command in (('accept7-probe.sh', publication), ('check-probe.sh', negative),
                          ('accept7-records.py', records)):
    path = Path('_build') / filename
    path.write_text(command)
    subprocess.run(['bash' if path.suffix == '.sh' else 'python3', path], check=True)
