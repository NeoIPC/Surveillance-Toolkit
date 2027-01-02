# Releasing

This repository publishes **five independently-versioned products** from one shared history. Each
has its own version file, its own tag stream, and its own GitHub Release stream:

| Product | Tag prefix | Version file (source of truth) | Release assets |
|---------|-----------|--------------------------------|----------------|
| NeoIPC Core Surveillance Protocol | `protocol-v*` | `doc/protocol/VERSION` | `NeoIPC-Core-Protocol*.pdf`, `NeoIPC-Core-Collection-Forms*.zip`, `compatibility.yml` |
| NeoIPC DHIS2 Metadata Package | `metadata-v*` | `metadata/VERSION` | `metadata-package/*.json`, data-dictionary CSV/XLSX, `compatibility.yml` |
| NeoIPC Surveillance Reports | `reports-v*` | `reports/VERSION` | `compatibility.yml` (the sources ship in the tag's source archive, which renders in English as it stands) |
| NeoIPC Infectious Agent List | `infectious-agents-v*` | `metadata/common/infectious-agents/VERSION` | `NeoIPC-Infectious-Agents-<ver>.tar.gz` (canonical YAML + reporting classification + po4a-localized YAMLs of both + UID map + `LICENSE.md` and `README.md`) |
| NeoIPC Antibiotics List | `antibiotics-v*` | `metadata/common/antibiotics/VERSION` | `NeoIPC-Antibiotics-<ver>.tar.gz` (substance/group/AWaRe/list-element CSVs + gettext translation catalogue + `LICENSE.md` and `README.md`) |

A release tag is `<product>-vMAJOR.MINOR.PATCH[-prerelease]`, where `-prerelease` is a standard semver
pre-release identifier (dot-separated alphanumerics), e.g. `reports-v0.0.1-alpha`, `protocol-v1.3.0-preview1`,
`metadata-v1.2.0`, `infectious-agents-v1.0.0-rc.1`. Because the products are independent you can cut a
release for any one without touching the others — subject to the incorporation rule below.

## Shared Inputs and the Incorporation Rule

The **infectious agent list** and the **antibiotics list** are shared inputs: the **protocol** compiles
them into its documents and the **metadata package** embeds them as option sets. Both are their own
products, so protocol and metadata **incorporate a specific released version** of each, declared in:

- `doc/protocol/compatibility.yml` (`incorporates.infectious-agents`, `incorporates.antibiotics`)
- `metadata/compatibility.yml` (same keys)

At every `protocol-v*` / `metadata-v*` release, CI enforces for each declared list that **(1)** the
`<list>-v<version>` release tag exists and **(2)** the list's committed source at the release commit is
**byte-identical** to what that release shipped (`git diff` against the tag). If a list changed since
its release, the product release **fails** — you must bump the list, release it, and update the
`compatibility.yml` first. This makes it impossible to ship a protocol/metadata release that
incorporates unreleased list content.

The content check tracks the committed source each list's consumers actually read. For the
infectious-agent list these are the canonical `NeoIPC-Infectious-Agents.yaml`, which both products read,
its UID map, which the metadata package takes every option's UID from, and the reporting classification
(`NeoIPC-Infectious-Agent-Reporting-Groups.yaml`), which the protocol prints with its list. The frozen
CSVs beside them are read by neither product. For the antibiotics list it is the
antibiotics/groups/AWaRe/list-element CSVs.
**Translations are out of scope** — the `.po` catalogues that the lists are translated from change
independently of the list content, and requiring a list re-release for every translation update before any
protocol/metadata release would be too strict.

**Consequence — release order.** The very first protocol/metadata release requires the two lists to be
released first (there is no `<list>-v*` tag until you cut it). Order: **release the lists →
then protocol/metadata**.

## Reports Compatibility (neoipcr / neoipc-app)

The reports are rendered by the `neoipcr` R package and drive the `neoipc-app` frontend's report
forms, so a reports release records the neoipcr + neoipc-app versions it was validated against in
`reports/compatibility.yml`. Those are **separate repositories**, so there is no in-repo content to
diff (unlike the lists above) — instead, at every `reports-v*` release CI verifies that each
`tested` version resolves to a **real tag** on its repo (`git ls-remote` against
`github.com/NeoIPC/neoipcr`, `github.com/NeoIPC/neoipc-app`): a published GitHub Release **or** an
immutable dev-snapshot tag (e.g. neoipcr's `v0.0.0.9000`, which is a pushed tag, not a formal Release).
The check is tag-existence. So a reports release can never claim compatibility with an unreleased
neoipcr/neoipc-app. Order: **release neoipcr + neoipc-app → then the reports** (and update
`reports/compatibility.yml` to the versions you validated against).

## How a Release Works

1. **Bump the product's version file and describe the version** on `main` (via a PR): edit the relevant
   `VERSION` file to the version you intend to release, and add a non-empty `## [<version>] - <date>`
   section to the `CHANGELOG.md` beside it — the `changelog-sections` job fails the pull request while
   that section is missing, and the release publishes it as the Release body. For a reports release,
   also update `reports/compatibility.yml` (the
   neoipcr / neoipc-app versions the reports were validated against). For a protocol/metadata release,
   make sure `compatibility.yml`'s incorporated list versions point at current list releases. For a
   metadata release, make sure `metadata/package-languages.yml` lists the languages the packages are to
   carry, each with its DHIS2 locale: from this pull request until the tag exists, on `main` and on every
   other pull request too, and for the tag itself, the `build-metadata` job fails while a listed language has
   a text without a finished translation, or gives two options of one option set the same name. It names what
   it finds. For an
   infectious-agent list release, move the entries out of `[Unreleased]` into the new section, leaving
   `[Unreleased]` empty: the list's append-only check lets the version `VERSION` names go untagged only
   while `[Unreleased]` lists no change.
2. **Push the release tag** `<product>-v<that-version>`, on a commit of `main` whose CI has passed. That single
   push triggers the release — there is no separate "publish a Release" step; CI creates the GitHub Release
   itself. If the tag's build fails for a reason outside the repository, such as the network, run it again. If it
   fails for what the commit holds, the version is spent, since a tag cannot be moved to a repaired commit: repair
   `main`, raise the version, and release that. For the infectious-agent list, push the tag before the next change
   to the list merges, since until then no clone can tell the release from its preparation.
3. CI (`.github/workflows/build.yml`) then, on the `<product>-v*` tag push:
   - validates the tag shape and that its version equals the released product's `VERSION` file;
   - rejects a moved / retagged tag and enforces the monotonic-version guard;
   - for a protocol/metadata release, runs the incorporation check above;
   - for a metadata release, checks the languages of `metadata/package-languages.yml` as in step 1;
   - builds **only** that product;
   - creates the GitHub Release (body from that changelog section; flagged **pre-release** automatically
     when the version carries a semver pre-release suffix) and attaches that product's assets.

The next version is **not** bumped automatically — bump the product's `VERSION` deliberately in the PR
that prepares the next release (step 1). Continuous CI (push / PR / manual dispatch) builds the protocol
and metadata products for validation but publishes nothing.

## Protocol Release Languages

Besides English, a protocol release publishes only the languages listed in
`doc/protocol/release-languages.yml`: each with the day an expert read and approved the language's
translated infection definitions, and a digest of the texts that approval covered. An approval is
tied to exactly those texts: when a definition or a translation later changes, the release withholds
the language and names it, until an expert approves the new state and the file carries its new digest.
A language the list carries but po4a never wrote fails the release, because the list promised it to
its readers. Every language po4a translates keeps being built on `main` and on pull requests, so
drafts stay readable; the list gates the release alone.

How a language gets onto the list:

1. An expert who reads the language reads its infection definitions — the "Infection Definitions"
   chapter of the protocol with its definition files, and the two sections that state which
   infections are counted — as that language currently holds them, under
   `doc/protocol/<language>/`.
2. A person records the approval in the file: the day, and the digest the module prints for it, after
   importing `scripts/modules/NeoIPC-Tools`:
   `Get-NeoIPCProtocolTranslationDigest -Catalogue po/documentation.<language>.po -ProtocolDirectory doc/protocol -Python <python>`.
   The entry merges as a pull request; the digest is machine-written, never typed.
3. From that day, a release publishes the language until a text of the set changes; a changed text
   takes the language out of releases, not out of builds, until a new approval.

## Notes

- The **"Latest release"** badge on the repository tracks whichever tag is newest by date across all
  streams; the tag prefix identifies the product. Pass `--latest=false` when publishing an off-stream
  release if you do not want it to claim the badge.
- Each product's version is independent; they do **not** have to move together. No catalogue header
  carries a version: `scripts/Invoke-Localization.ps1` deletes `Project-Id-Version` from every template it
  writes, since a stamped version goes stale as soon as a product's version moves, so a release has no
  catalogue header to bring into step.
- The **metadata** packages are **generated build artifacts**, never committed (see
  `metadata/dist/README.md`); they exist only as Release assets and CI build artifacts. The **reports**
  product has **no** generated package: its sources ship in the tag's auto source archive (a slimmer bundle is
  deferred), alongside the attached `compatibility.yml`. The archive renders in English as it stands. For any
  other language, `scripts/Invoke-Localization.ps1 -Update` writes the localized files first, which the
  repository does not hold; it needs po4a, which the archive leaves out, being a Git submodule (`tools/po4a`).
