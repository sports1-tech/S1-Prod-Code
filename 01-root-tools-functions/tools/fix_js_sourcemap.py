#!/usr/bin/env python3
"""Repair a broken sourceMappingURL pragma on Flutter's main.dart.js.

Flutter `--source-maps` sometimes emits:
  })() sourceMappingURL=main.dart.js.map
instead of:
  })()
  //# sourceMappingURL=main.dart.js.map

Browsers then refuse to parse main.dart.js, so the splash freezes at 90%
and the app never paints.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path


def fix_file(path: Path) -> bool:
    text = path.read_text(encoding='utf-8', errors='surrogateescape')
    fixed, n = re.subn(
        r'\)\}\)\(\) sourceMappingURL=',
        ')})()\n//# sourceMappingURL=',
        text,
    )
    if n == 0:
        return False
    path.write_text(fixed, encoding='utf-8')
    print(f'{path}: repaired {n} broken sourceMappingURL pragma(s)')
    return True


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else 'build/web')
    target = root / 'main.dart.js'
    if not target.exists():
        print(f'{target}: missing', file=sys.stderr)
        return 1
    if not fix_file(target):
        print(f'{target}: sourceMappingURL already ok')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
