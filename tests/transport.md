# Testing interrupted streams

Use a disposable NetBSD client and Linux guest on an isolated link. Follow the README to pin the guest key and configure the forced command. Keep a separate console on each system. Never reuse the test keys outside the lab.

Run `make test-client` on NetBSD and `make test` as an unprivileged user on Linux. Check the real connection from the NetBSD checkout with `PATH="$PWD:$PATH" make smoke`. Verify that no agent, display or port forwarding is active.

For a manual loss test, run the following on the client. Shut down the disposable guest from its own console once bytes arrive in `partial`. Choose a sufficiently large count for the link. Use an empty private directory for output.

```sh
umask 077
work=$(mktemp -d) || exit 1
status=0
dd if=/dev/zero bs=65536 count=4096 2>/dev/null |
    timeout -k 5 120 ./lc run cat >"$work/partial" 2>"$work/diagnostic" || status=$?
printf 'status %s\n' "$status"
wc -c <"$work/partial"
cat "$work/diagnostic"
```

Expect SSH status 255, fewer than 268435456 bytes on stdout and a diagnostic on stderr. A timeout from the outer command indicates the test deadline expired. A successful full copy means the shutdown was too late. SSH probes the server after five seconds of inactivity with a limit of three unanswered probes. Scheduling and queued traffic affect detection time. Keep an independent deadline for batch work.

The client makes one request. Treat any partial output as incomplete. Restore the same isolated guest with its original pinned key, then explicitly run `make smoke` again. A later successful command cannot establish the outcome of an earlier interrupted operation.
