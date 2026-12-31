# lc — Linux Communicator

Linux Communicator runs a small set of Linux command-line programs from a BSD terminal. The client forwards standard input to a Linux guest and returns standard output, diagnostics and the exit status. The Linux guest must already be running.

```sh
lc list
lc run uname -s
printf 'one\ntwo\n' | lc run wc -l
```

The last two commands should print `Linux` and `2`. This first prototype supports pipelines. It does not launch a VM, emulate Linux system calls, mount host directories or display graphical applications.

## Supported commands

| Command | Arguments |
| --- | --- |
| `cat` | Standard input only |
| `wc` | No argument or one of `-l`, `-w`, `-c` |
| `uname` | No argument or one of `-s`, `-m`, `-r` |
| `grep` | `-F PATTERN` on standard input only |
| `echo` | Literal argument vector interpreted by the guest's echo program |

For example, filter a stream using a fixed string.

```sh
printf 'first.txt\nsecond.csv\n' | lc run grep -F '.txt'
```

This prints `first.txt`. A match returns 0 and no match returns 1. The helper passes the pattern through `-e` so a leading dash is part of the pattern. File arguments are rejected. Upgrade the Linux helper to add this command to an existing installation. The BSD client remains compatible.

## Set up a private test guest

Use a dedicated, unprivileged Linux account on a private VM. Disable password login and forwarding for that account. The guest needs a C99 compiler for the build, an SSH server with forced-command support and the programs at the absolute paths listed in lc-guest.c.

Build as an ordinary user. Run the install target with permission to write under /usr/local.

```sh
make
make test
make install-guest
```

On the BSD machine, install just the shell client with `make install-client`. It needs a POSIX shell, od, tr and OpenSSH. No C compiler is required on the client.

Use a dedicated SSH identity. On the **guest**, configure the client's public key in the dedicated account's authorized_keys with a forced command. For OpenSSH, place the restrictions and actual public key on one line.

```text
restrict,command="/usr/local/libexec/lc-guest" ssh-ed25519 REPLACE_WITH_PUBLIC_KEY
```

The helper reads SSH_ORIGINAL_COMMAND. A normal unrestricted shell login will not invoke it. The helper refuses root. Do not grant the guest account sudo access or access to private host files.

On the **client**, define the alias in ~/.ssh/config. Replace the example address with the private guest address. Verify the host key against the guest console and add it to known_hosts before use. The client refuses unknown host keys and does not prompt for passwords.

```text
Host lc-linux
    HostName 192.0.2.2
    User lc
    IdentityFile ~/.ssh/lc_ed25519
    IdentitiesOnly yes
```

Run `make smoke` (or `sh tests/smoke.sh`) on the BSD client to check the connection, Linux identity, line counting, binary transfer, literal arguments, fixed-string matching and error handling. The test creates a temporary directory and removes it on exit.

## Transport

The request is the ASCII tag LC1, a space and lowercase hexadecimal bytes. Each argument including the program name ends with a zero byte before encoding. The maximum is 64 arguments and 4,096 decoded bytes including delimiters. Standard input remains available for binary data. Program arguments are visible in process listings and may appear in server logs, so do not use them for secrets.

The Linux helper validates the complete request and calls execve with a fixed path and minimal environment. No command string is evaluated. Exit 64 means unsupported usage, 65 malformed input, 77 a privileged guest account and 126 a missing or unusable executable. SSH typically returns 255 for connection failures. There is no local execution fallback.

## Development

`make test` requires Linux, Python 3 and a non-root user. Local tests use an SSH test double. When OpenSSH is installed, an additional test forces a connection failure without opening a socket and checks that no command runs locally. Use the separate smoke test for a real guest. The project is licensed under the [GNU Affero General Public License](LICENSE).
