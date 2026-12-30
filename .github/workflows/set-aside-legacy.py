"""Use the macOS 15 runner's Swift 6.2 compiler and macOS 26 SDK on this disposable checkout."""
from pathlib import Path

for file, arg in (("scripts/build.sh", '[ "$CONFIG" = debug ] && SWIFT_ARGS+=(-Xswiftc -enable-incremental-file-hashing)'),
                  ("scripts/harness-cracore.sh", " -enable-incremental-file-hashing")):
    p = Path(file)
    s = p.read_text()
    assert s.count(arg) == 1
    p.write_text(s.replace(arg, ""))

# Keep the old-OS paths intact. The SDK lacks declarations only used on macOS 27.
for file, count in (("Services/LanguageModelFailure", 1), ("UI/MenuItemImage", 2), ("UI/ShellView", 2), ("UI/LayerCorners", 1)):
    p = Path("Sources/Cra", file + ".swift")
    new = []
    found, active, depth = 0, False, 0
    for line in p.read_text().splitlines():
        if line.lstrip().startswith(("if #available(macOS 27", "@available(macOS 27")):
            found += 1
            new.append("#if compiler(>=6.4)")
            active = True
        new.append(line)
        if active:
            depth += line.count("{") - line.count("}")
            if not depth and not line.startswith("@available"):
                new.append("#endif")
                active = False
    assert found == count and not active
    p.write_text("\n".join(new) + "\n")
