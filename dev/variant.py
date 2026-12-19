"""Make a copy of index.html with a different sync server, or with sync off.
usage:  python3 dev/variant.py OUT.html                      # sync off (e.g. for the Claude page)
        python3 dev/variant.py OUT.html URL PUBLISHABLE_KEY  # e.g. the local test server
"""
import re, sys
root = __file__.rsplit('/dev/', 1)[0]
s = open(f'{root}/index.html').read()
url = sys.argv[2].rstrip('/') if len(sys.argv) > 2 else ''
key = sys.argv[3] if len(sys.argv) > 3 else ''
s, n1 = re.subn(r"const CLOUD = \{[^}]*\};", f"const CLOUD = {{ url: '{url}', key: '{key}' }};", s)
s, n2 = re.subn(r" connect-src [^;\"]*;", f" connect-src {url};" if url else "", s)
assert n1 == 1, 'CLOUD line not found'
open(sys.argv[1], 'w').write(s)
print('wrote', sys.argv[1], 'sync:', url or 'off')
