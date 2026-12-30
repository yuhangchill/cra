"""Fork-only check of Cra's existing history snapshot SQL with a live synthetic WAL."""
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import time

core = Path("Packages/CraCore/Sources/CraCore")
imports = Path("Sources/Cra/Services/Import")

def section(file, start, end):
    text = (imports / file).read_text()
    a = text.index(start)
    return text[a:text.index(end, a) + len(end)]

# Compile only the SQLite utility types and the history reader, with no browser or profile on disk.
source = "\n".join([
    "import Foundation\nimport SQLite3",
    (core / "HistoryVisits.swift").read_text(),
    (core / "WholeHistoryImport.swift").read_text(),
    section("CredentialImport.swift", "enum SQLite {", "\n}"),
    section("CredentialImport.swift", "final class SQLiteSnapshot {", "\n}"),
    "enum ChromiumImporter {",
    section("ChromiumImporter.swift", "    static func copyWholeHistory(", "\n    }"),
    "}",
    "let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)",
    "let dest = URL(fileURLWithPath: CommandLine.arguments[2])",
    "print(ChromiumImporter.copyWholeHistory(profile: dir, to: dest))"
])

with tempfile.TemporaryDirectory() as build:
    swift = Path(build) / "main.swift"
    swift.write_text(source)
    exe = Path(build) / "copyHistory"
    subprocess.run(["swiftc", str(swift), "-o", str(exe)], check=True)

    for n in (3,100000):
        with tempfile.TemporaryDirectory() as tmp:
            src=Path(tmp)/"History"
            dest=Path(tmp)/"copy"
            con=sqlite3.connect(src)
            con.executescript('PRAGMA journal_mode=WAL;PRAGMA wal_autocheckpoint=0;CREATE TABLE urls (id INTEGER PRIMARY KEY, url TEXT, title TEXT, visit_count INT, typed_count INT,last_visit_time INT,hidden INT); CREATE TABLE visits(url INT,transition INT); CREATE INDEX byurl ON visits(url);')
            con.executemany("INSERT INTO urls VALUES (?,?,?,2,1,13410000000000000,0)",((i,'https://example.test/'+str(i),'test') for i in range(1,n+1)))
            con.executescript("UPDATE urls SET hidden=1 WHERE id=1; INSERT INTO visits VALUES (2,0),(3,536870912);")
            con.commit()
            assert Path(str(src)+'-wal').stat().st_size>0
            con.execute("INSERT INTO urls VALUES(0,'pending','test',1,0,13410000000000000,0)")
            start=time.monotonic()
            assert subprocess.check_output([exe,tmp,dest]).strip()==b'true'
            dt=time.monotonic()-start
            con.commit()
            assert con.execute("select count(*) from urls").fetchone()==(n+1,)
            out=sqlite3.connect(dest)
            assert out.execute("select count(*) from pages").fetchone()==(n-2,)
            assert out.execute("select count(*) from pages where url in ('https://example.test/1','https://example.test/2','pending')").fetchone()==(0,)
            assert out.execute("select count(*) from pages where url='https://example.test/3'").fetchone()==(1,)
            out.execute("delete from pages")
            out.commit()
            assert con.execute("select count(*) from urls").fetchone()==(n+1,)
            print('PASS: committed',n,'visible',n-2,'seconds',round(dt,3),'unchanged source with later commit',n+1)
            out.close(); con.close()
