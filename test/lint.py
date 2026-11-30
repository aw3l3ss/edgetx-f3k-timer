import re, sys

API = set("""
print type tostring tonumber pcall select error assert ipairs pairs next unpack
require load loadstring setmetatable getmetatable rawget rawset collectgarbage
string math table io os
lcd model getValue getFieldInfo getFlightMode getTime getDateTime getRotEncMode
getAvailableMemory getUsage getGeneralSettings getVersion loadScript killEvents
playFile playNumber playDuration playTone playHaptic flushAudio
getSwitchValue getSwitchIndex getSwitchName getSourceIndex getSourceValue
getSourceName switches sources popupInput popupWarning popupConfirmation
""".split())

bad = 0
for path in sys.argv[1:]:
    lines = open(path, encoding='utf-8').read().split('\n')
    decl = {}          # только "local function": для них важен порядок
    known = set()      # любые локальные имена, включая "local a, b, c"
    for i, l in enumerate(lines, 1):
        m = re.match(r'\s*local function ([\w_]+)', l) or re.match(r'\s*local ([\w_]+)\s*=\s*function', l)
        if m:
            decl.setdefault(m.group(1), i)
            known.add(m.group(1))
            continue
        m = re.match(r'\s*local\s+([\w_,\s]+?)\s*(=|$)', l)
        if m:
            for nm in m.group(1).split(','):
                nm = nm.strip()
                if nm: known.add(nm)
    locals_ = known
    for i, l in enumerate(lines, 1):
        for m in re.finditer(r'(?<![\w.:])([a-z_][\w_]*)\s*\(', l.split('--')[0]):
            name = m.group(1)
            if name in API or name in ('if','for','while','and','or','not','return','then','do','end','function','elseif','local','in'):
                continue
            if name not in locals_:
                print(f"  {path}:{i}: вызов необъявленной функции '{name}()'")
                bad += 1
            elif name in decl and i < decl[name]:
                print(f"  {path}:{i}: вызов '{name}()' до объявления (строка {decl[name]})")
                bad += 1
print("ЛИНТЕР: " + ("чисто" if bad == 0 else f"{bad} проблем"))
sys.exit(1 if bad else 0)
