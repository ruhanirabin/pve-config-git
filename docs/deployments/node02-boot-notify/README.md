# Node02 DNS-first boot notification

Applied November 29, 2026, on pve-node02. This is host configuration, installed separately from the standard PCG installer.
It does not require a Docker Compose redeployment.

## What failed

Both Proxmox hosts use Technitium at 192.168.68.168 (node02 LXC 114).
On November 26 the old notifier began at 02:43:49 Malaysia time and timed out
at 02:44:24. Guest startup began at 02:45:22; DNS CT 114 started at 02:46:56.
Network-online was reached before DNS existed. Node01's PCG notifier succeeds
while node02's DNS is already running.

## Applied changes

- CT 114 startup changed from `order=16,up=5` to `order=1,up=30`.
  Other guests retain their order: MQTT 2, Zigbee2MQTT 3, HA 4, remaining guests
  later. DNS starts first and stops last in normal Proxmox reverse shutdown order.
  The 30-second delay gives DNS a head start, but is not a guest readiness gate.
- Installed the unmodified PCG v0.8.2 boot script, sender, library, version file,
  and canonical `pcg-boot-notify.service` from `ruhanirabin/pve-config-git`
  commit `b4bff47ebe9ec2ee3d462d5a7b9e280327f72009`.
- Created private `/root/.pcg-agent.env` containing only existing notification
  credentials and bounded sender settings. No credentials are stored in Git.
- Installed this directory's readiness helper at
  `/usr/local/bin/pcg-wait-telegram-ready.sh` and override at
  `/etc/systemd/system/pcg-boot-notify.service.d/override.conf`.
- Disabled and removed `proxmox-bootup-telegram.service` and its old
  `/usr/local/bin/proxmox-boot-notify.sh`. Their rollback copies and the original
  CT configuration remain in `/root/boot-notify-rollback-20261129` (mode 0700).
- Left backup/shutdown units, PVEXB, shared `send_telegram.sh`, and legacy
  environment files intact because other services still own/use them.

This is a notification-only migration. It is not a full PCG CLI, backup, or
shutdown installation; do not assume `pcg doctor`/`pcg upgrade` is available.
The PCG repository itself was not changed or released. A future full migration
must preserve this local drop-in and helper.

## Retry and readiness behavior

The canonical unit now waits for `pve-guests.service`. Readiness checks the
credential-free Telegram HTTPS root, using node02's configured DNS, up to 20
attempts (10-second request limit plus 5-second pauses). The sender then makes
its bounded attempts. The service has a 420-second per-start limit and retries
failures after 30 seconds, with three starts allowed per 30-minute interval.

PCG v0.8.2's boot script logs send failure but exits successfully. The override
replaces its unconditional post-start retry with a check for the boot-ID success
lock, making failed delivery visible to systemd and eligible for retry. It also
avoids resending after success. No public DNS fallback was introduced.

## Verification and remaining checks

Bash syntax, systemd unit validation, enabled state, removed legacy unit, and
guest configuration were checked live. The readiness helper succeeded on node02;
Technitium answered Telegram A queries over UDP and TCP. Fixture tests confirmed
readiness success and exhausted-retry failure without contacting Telegram.

No host/guest reboot or restart occurred. The notifier was enabled without
starting it. No test Telegram message was sent. Next boot must verify DNS starts
before MQTT/HA, actual DNS readiness, and notification delivery. Guest order
alone cannot guarantee that applications are ready. Shutdown sequencing was not
exercised. A startup failure in DNS can still affect dependent guests.

## Rollback

Disable `pcg-boot-notify.service`. Restore the saved legacy service and script
from the root-only rollback directory, daemon-reload, and enable the old unit
without starting it. Restore CT 114's old startup value only if intentionally
reversing the DNS-first decision. Preserve notification credentials and logs.
Do not remove the shared PVEXB sender or backup/shutdown services.

## Source ownership

This directory is the canonical source for the node02 override and readiness
helper. The standard PCG unit/scripts remain in `systemd/` and `bin/`.
The change does not alter default installer behavior or create a new PCG release.

To reapply the host override after installing the canonical notification files:

```sh
install -m 0755 pcg-wait-telegram-ready.sh /usr/local/bin/pcg-wait-telegram-ready.sh
install -d -m 0755 /etc/systemd/system/pcg-boot-notify.service.d
install -m 0644 pcg-boot-notify-override.conf /etc/systemd/system/pcg-boot-notify.service.d/override.conf
systemd-analyze verify /etc/systemd/system/pcg-boot-notify.service
systemctl daemon-reload
systemctl enable pcg-boot-notify.service
```

Run from this directory as root on node02. This enables the next-boot notifier
without sending a message immediately. It assumes the canonical scripts and
private notification environment are already installed as recorded above.
