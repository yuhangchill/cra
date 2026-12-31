"""Read the English detail height from Cra's own geometry probe. No screenshot or layout changes."""
from pathlib import Path
import sys, subprocess, os

if sys.argv[1:] == ['--instrument']:
    p = Path('Sources/Cra/App/AppDelegate+DebugURL5.swift')
    source = p.read_text()
    marker = '            let problems = SettingsRowLayout.problems()'
    assert source.count(marker) == 1
    log = r'''            for row in SettingsRowSizes.rows.values where row.title == "Set tabs aside for later" {
                CraLog.note("set aside layout \(label): detailLines=\(row.detailLines) picture=\(row.picture != nil) textHeight=\(row.text) lineHeight=\(SettingsRowSizes.line)")
            }
'''
    p.write_text(source.replace(marker, log+marker))
    sys.exit(0)

assert 'CRA_TIDY_FAKE_MODEL' not in os.environ
scenario = Path('Tests/Scenarios')
failed = []
def run(name, source, expected=''):
    (scenario / (name + '.scenario')).write_text(source)
    result = subprocess.run(['scripts/scenario.sh',name])
    path = Path('build/scenarios',name,'cra.log')
    data = path.read_text() if path.is_file() else ''
    for line in data.splitlines():
        if any(k in line for k in ('settings layout ', 'set aside layout ', 'settings switches ', 'settings rows ', 'today organizer ', 'folder rename:', 'today order ', 'rename selection ', ' loaded 127.0.0.1', 'selected tab collected:')):
            print(line,flush=True)
    if result.returncode or not data or (expected and expected not in data):
        failed.append(name)
for state,value in [('off','false'),('on','true')]:
    name = 'en-aside-' + state
    run(name,'''env CRA_L10N_LANGUAGE=en
arg -AppleLanguages
arg (en)
seed settings.json {"hasSeenImportPrompt":true,"toolbarDefaultMigrated":true,"showToolbar":false,"tidyTabs":false,"setTabsAside":'''+value+'''}
cra://debug?activate=1
wait 0.5
cra://debug?settingsPane=tabs/behavior
wait 2
cra://debug?settingsRows=STATE&find=Set tabs aside for later
expect-log settings rows STATE: Set tabs aside for later=shown$
cra://debug?settingsSwitches=STATE
cra://debug?settingsLayout=STATE
wait 0.5
'''.replace('STATE',state), 'set aside layout '+state+': detailLines=1 picture=false')
if sys.argv[1:] == ['--sequoia']:
    case = (scenario / 'collect-today.scenario').read_text().replace('env CRA_TIDY_FAKE_MODEL=off\n','')
    assert 'CRA_TIDY_FAKE_MODEL' not in case
    run('sequoia-aside',case,'today organizer pair: Set Aside')
else:
    run('collect-today',(scenario / 'collect-today.scenario').read_text(),'today organizer pair: Set Aside')
if failed:
    raise SystemExit("Failed: "+', '.join(failed))
