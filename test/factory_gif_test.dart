import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/python.dart';

void main() {
  test('a build sem pasta de GIFs do usuário mantém os GIFs de fábrica',
      () async {
    final root = await Directory.systemTemp.createTemp('minitela-factory-gif-');
    addTearDown(() async {
      if (root.existsSync()) {
        await root.delete(recursive: true);
      }
    });

    final result = await runPython([
      '-c',
      '''
import os, shutil, zipfile
from pathlib import Path
root = Path(r"${Directory.current.path}")
work = Path(r"${root.path}")
shutil.copytree(root / "ahmi" / "factory", work / "ahmi" / "factory")
(work / "ahmi").mkdir(exist_ok=True)
for name in ("build_project.py", "build_climate.py"):
    shutil.copy2(root / "ahmi" / name, work / "ahmi" / name)
shutil.copytree(root / "assets" / "icons", work / "assets" / "icons")
(work / "assets" / "gifs").mkdir(parents=True)
user_gif = (root / "assets" / "gifs" / "slot-2.gif").read_bytes()
(work / "assets" / "gifs" / "slot-1.gif").write_bytes(user_gif)
env = os.environ.copy()
env.pop("MINITELA_GIF_DIR", None)
import subprocess, sys
subprocess.run([sys.executable, str(work / "ahmi" / "build_project.py")], check=True, cwd=work / "ahmi", env=env)
with zipfile.ZipFile(work / "ahmi" / "factory" / "file.zip") as factory:
    original = factory.read("1i1h1e37393671471.gif")
with zipfile.ZipFile(work / "ahmi" / "file.zip") as built:
    compiled = built.read("1i1h1e37393671471.gif")
assert compiled == original, "a build trocou o GIF de fábrica"
env["MINITELA_GIF_DIR"] = str(work / "assets" / "gifs")
subprocess.run([sys.executable, str(work / "ahmi" / "build_project.py")], check=True, cwd=work / "ahmi", env=env)
with zipfile.ZipFile(work / "ahmi" / "file.zip") as built:
    compiled = built.read("1i1h1e37393671471.gif")
assert compiled == user_gif, "a aplicação não usou o GIF do usuário"
print("ok")
''',
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });
}
