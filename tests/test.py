# SPDX-License-Identifier: AGPL-3.0-only
"""Local client/helper contract tests. No network, VM, or key is required."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GUEST = ROOT / 'lc-guest'


class Contract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not os.getuid():
            raise RuntimeError('run tests as a non-root user')
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        ssh = Path(cls.tmp.name) / 'ssh'
        ssh.write_text('''#!/bin/sh
set -eu
while [ "$1" != lc-linux ]; do shift; done
shift
[ "$#" = 2 ] && [ "$1" = LC1 ] || exit 99
case "$2" in *[!a-f0-9]*) exit 98 ;; esac
export SSH_ORIGINAL_COMMAND="$*"
exec "$HELPER"
''')
        ssh.chmod(0o700)
        cls.env = dict(os.environ, PATH=cls.tmp.name + ':' + os.environ['PATH'],
                       HELPER=str(GUEST))

    def client(self, *args, data=b''):
        return subprocess.run(['sh', ROOT / 'lc', *args], env=self.env, input=data,
                              capture_output=True, timeout=10)

    @unittest.skipUnless(shutil.which('ssh'), 'OpenSSH client unavailable')
    def test_transport_failure(self):
        # Fail inside OpenSSH without resolving a host or opening a socket.
        # A local echo fallback would print the marker and falsely return 0.
        with tempfile.TemporaryDirectory() as tmp:
            ssh = Path(tmp) / 'ssh'
            ssh.write_text('#!/bin/sh\nexec "$OPENSSH" -F /dev/null '
                           '-o ProxyCommand=false "$@"\n')
            ssh.chmod(0o700)
            env = dict(self.env, OPENSSH=shutil.which('ssh'),
                       PATH=tmp + ':' + self.env['PATH'])
            result = subprocess.run(['sh', ROOT / 'lc', 'run', 'echo', 'local-marker'],
                                    input=b'', env=env, capture_output=True, timeout=10)
            self.assertEqual(result.returncode, 255)
            self.assertFalse(result.stdout)
            self.assertTrue(result.stderr)

    def test_smoke(self):
        client = Path(self.tmp.name) / 'lc'
        client.write_bytes((ROOT / 'lc').read_bytes())
        client.chmod(0o700)
        subprocess.run(['sh', ROOT / 'tests/smoke.sh'], env=self.env,
                       timeout=30, check=True, stdin=subprocess.DEVNULL)

    def test_list(self):
        result = self.client('list')
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.splitlines(), [b'cat', b'echo', b'grep', b'uname', b'wc'])

    def test_filter(self):
        for pattern in ['a.b', '-f', '--help', '$(uname)', 'a b']:
            line = (pattern + '\n').encode()
            result = self.client('run', 'grep', '-F', pattern, data=b'axb\n' + line)
            self.assertEqual(result.returncode, 0)
            self.assertEqual(result.stdout, line)
            self.assertFalse(result.stderr)
        result = self.client('run', 'grep', '-F', 'absent', data=b'word\n')
        self.assertEqual((result.returncode, result.stdout, result.stderr), (1, b'', b''))

    def test_args(self):
        for word in ['a\nb', 'a\tb', 'x y', '$(false)', '*', '☃', '']:
            result = self.client('run', 'echo', word)
            self.assertEqual(result.stdout, (word + '\n').encode())
            self.assertEqual(result.returncode, 0)

    def test_length(self):
        for n, status in [(4090, 0), (4091, 65)]:
            self.assertEqual(self.client('run', 'echo', 'x' * n).returncode, status)
        self.assertEqual(self.client('run', 'echo', *([''] * 63)).returncode, 0)
        self.assertEqual(self.client('run', 'echo', *([''] * 64)).returncode, 64)

    def test_closed_catalog(self):
        for args in [[], ['run'], ['list', 'extra'], ['run', 'cat', '/tmp/file'],
                     ['run', 'wc', '--files0-from=-'], ['run', 'uname', '-a'],
                     ['run', 'grep', '-F'], ['run', 'grep', '-f', 'file'],
                     ['run', 'grep', '-F', 'text', 'file'], ['run', '/bin/sh'], ['run', 'sh', '-c', 'true']]:
            self.assertEqual(self.client(*args).returncode, 64)

    def test_malformed(self):
        for value in ['', 'LC2 00', 'LC1 1', 'LC1 zz', 'LC1 61',
                      'LC1 ' + '00' * 65, 'LC1 ' + '00' * 4097]:
            result = subprocess.run([GUEST], env={'SSH_ORIGINAL_COMMAND': value},
                                    capture_output=True, timeout=3)
            self.assertEqual(result.returncode, 65)
            self.assertFalse(result.stdout)

    def test_empty_input(self):
        result = self.client('run', 'wc', '-c')
        self.assertEqual(result.stdout.strip(), b'0')


if __name__ == '__main__':
    unittest.main(verbosity=2)
