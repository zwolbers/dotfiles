# Working on Codex isolation

Read `README.md` for the security model, provisioning procedure, and known
startup failures before changing the launchers or service.

- Keep public documentation about behavior, security invariants, and
  troubleshooting. Omit personal device details and machine-specific incident
  histories; use placeholders for hostnames in diagnostic examples.
- Preserve the dedicated `codex` account, home hiding, read-only system tree,
  Tailscale restrictions, and separate normal/dotfiles state roots.
- Follow the README's project workflows: ordinary checkouts belong under
  `/home/codex/Projects`, with existing contents normalized by
  `codex-share-project`. A symlink into a hidden home does not grant access.
  Use `codex-dotfiles` for the canonical dotfiles checkout.
- Keep `NoNewPrivileges=yes`. Leave `RestrictSUIDSGID` disabled because its
  `openat2()` filter prevents modern bubblewrap from starting. Diagnose sandbox
  setup failures before changing approval rules or inner sandbox defaults.
- Keep the shared socket bind limited to `/tmp/codex-daemon-<codex-uid>`;
  preserve private temporary directories for everything else.
- Change repository sources rather than installed copies under `/usr` or
  `/etc`. For packaged policy changes, bump `pkgrel`, run
  `make codex-isolation-checksums`, then `make codex-isolation-package` from the
  repository root. Documentation-only changes need no package release bump.
- Use the configuration-ownership and maintenance tables to distinguish
  packaged defaults, generated host policy, per-profile preferences, and
  standalone CLI updates. For rollback or removal, follow the README and
  preserve project ownership, authentication, and session data.
- After installation, both `codex-isolationctl probe normal` and
  `codex-isolationctl probe dotfiles` must pass as the normal account. Reopen
  terminal sessions and restart an already-running Remote service after
  hardening changes; existing processes retain inherited syscall filters.
- When working as the isolated account, provide host administrative commands
  for the normal user to run. Distinguish a command escaping Codex's inner
  sandbox from gaining sudo privileges; the outer boundary still applies.
- Keep authentication, pairing codes, session databases, logs, and other
  runtime state out of Git. Successful isolation probes do not verify phone
  pairing or Remote connectivity.
