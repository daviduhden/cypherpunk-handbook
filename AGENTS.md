# AGENTS.md

Instructions for agents working in The Cypherpunk Handbook repository. Read
`docs/ARCHITECTURE.md` for the source, generated-file, and workflow map.

## Project

The Cypherpunk Handbook is a static documentary website about security,
privacy, and anonymity. Published pages are hand-authored HTML. There is no
Markdown source for site content and no static-site generator, package manager,
Makefile, or build step. Perl scripts generate the feeds and sitemap and
validate the site; a GitHub Actions workflow archives and signs the repository.

Write documentation and code comments in U.S. English. Keep article prose in
the voice and register the author chose.

## Architecture and sources of truth

| Path | Role | Edit directly? |
| --- | --- | --- |
| `articles/*.html` | Hand-authored articles; source of truth for content and article metadata | Yes |
| `index.html` | Hand-curated article listing | Yes, or via `scripts/update-articles.pl` |
| `data/articles.json` | Hand-maintained index: filename, publication date, title | Yes |
| `templates/articles.html` | Manual reference page, not a build input | Only as documentation |
| `styles.css`, `images/` | Site styling and local assets | Yes, when the task requires it |
| `feeds/articles.xml` | Generated from article HTML by `scripts/rebuild-feeds.pl` | No: regenerate |
| `sitemap.xml` | Generated from public HTML by `scripts/rebuild-sitemap.pl` | No: regenerate |
| `archive/` | CI-produced tarball, checksum, signature, public key | No: never edit |
| `scripts/` | Perl/shell maintenance and validation tools | Yes, when the task requires it |
| `t/` | Perl regression tests (`Test::More`/`prove`) | Yes, when the task requires it |
| `README.md`, `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `docs/` | GitHub and maintainer documentation; excluded from archives and server sync | Yes, as repository documentation only |

Article HTML is the source. Do not introduce Markdown as a site source, a
generator, or a template engine, and do not assume one exists.
`data/articles.json` is not generated; `t/integrity.t` requires every article
to be listed, every listed file to exist, and each `title_en`/`title_es` to
match the page `<h1>`.

`data/articles.json`'s `pubdate` is the publication date. An article's
`<time datetime="...">` is its last-modified date and is what the feed uses.
Do not "sync" these fields.

## Verified commands

Run commands from the repository root. There is no build target.

| Kind | Command | Notes |
| --- | --- | --- |
| Tests | `prove t` | Offline; isolated fixtures. `t/links.t` skips without `tidy`. |
| Broadest gate | `perl scripts/validate-website.pl --check-all` | Implies `--check` and internal link checking; runs `prove` plus optional linters. Requires `tidy`, `xmllint`, `dprint`, and `jq` for present file types. Does not enable spelling or external-link checks. |
| Format/validate only | `perl scripts/validate-website.pl --check` | Read-only for target files; may create temp reports, and dprint may resolve plugins over the network. |
| Generate feeds | `perl scripts/rebuild-feeds.pl` | Rewrites `feeds/articles.xml` (or `blog.xml` if present). Keep committed URLs root-relative; do not use `--base-url` for committed feeds. |
| Generate sitemap | `perl scripts/rebuild-sitemap.pl` | Rewrites `sitemap.xml` from public HTML, excluding `archive/`, `templates/`, and generated directories. |
| Add index entry | `perl scripts/update-articles.pl` | Interactive; writes only `index.html`; does not create the article. |
| Insert feed item | `perl scripts/update-feeds.pl [--replace] [ARTICLE]` | Interactive; `ARTICLE` optionally supplies the date. Automatically runs `rebuild-feeds.pl` when executable, which normally discards the prompted values. Prefer direct regeneration. |
| Perl syntax | `for f in scripts/*.pl; do perl -c "$f" || exit 1; done` | Static analysis only. |
| Shell syntax | `for f in scripts/*.sh; do sh -n "$f" || exit 1; done` | Static analysis only. |
| Perl lint | `perlcritic scripts/*.pl` | Uses `.perlcriticrc`. |
| Shell lint | `shellcheck -s sh scripts/*.sh` | Optional; not a substitute for `sh -n`. |
| HTML links | `htmltest -c .htmltest.yml` | Offline; checks internal links, anchors, images, and metadata. |
| CSS lint | `stylelint styles.css --config .stylelintrc.json` | Uses the checked-in config. |

Do **not** run bare `perl scripts/validate-website.pl`: `--apply` is the
default and rewrites matched HTML, XML, SVG, CSS, JS, and JSON in place. Use
`--check`, or `--noapply` when you explicitly need apply-mode defaults
disabled.

There is no tested "build" phase. Feed and sitemap generation are the
build-like steps, and they modify tracked files.

## Testing and validation policy

- Run `prove t` after changing scripts, tests, article metadata, or generated
  artifacts. Run it from the repository root.
- Regenerate feeds and sitemap before testing. `t/reproducible.t` compares
  committed files byte-for-byte with fresh generator output.
- `t/integrity.t` checks `data/articles.json`, article `<h1>` text, feed links
  and GUIDs, and sitemap coverage. It reads the live working tree.
- `t/reproducible.t` reads the live tree but writes only to a temporary clone.
- `t/links.t` requires `tidy`; without it the file skips rather than fails.
- `t/shell.t` stubs external conversion tools, but requires `sh`, `mktemp`,
  `find`, and `sed`.
- Both `.github/workflows/agent-knowledge-validation.yml` and
  `.github/workflows/archive.yml` are manual-only (`workflow_dispatch`). The
  agent workflow executes the shared validator contract tests and worktree
  gate; the archive workflow separately archives, signs, commits, and
  pushes a direct child of the selected main revision. Never rewrite
  history. Do not trigger the archive workflow for validation.
- For documentation-only changes, still check YAML, relative paths, commands,
  `git diff --check`, and the final diff. Full site tests are not required
  unless the change touches site sources or generated artifacts.
- Distinguish four levels in reports: static analysis (`perl -c`, `sh -n`,
  linters), generation (rebuild scripts), tests (`prove t`), and real or
  end-to-end checks (`--check-all`, external-link checks, manual browser
  inspection). Do not describe one as another.

## Content and editorial rules

- Classify each statement as a verifiable fact, operational instruction, threat
  model, opinion, historical account, or anonymity/privacy claim. Preserve that
  distinction in edits.
- For security recommendations, record the supported product version, source,
  and date ("as of YYYY-MM-DD"). Prefer primary sources: vendor documentation,
  man pages, standards, release notes, source code, and CVE/NVD records.
- Do not invent commands, features, versions, citations, or test results.
  Qualify unverified claims or mark them as the author's opinion.
- Avoid absolute promises ("100% secure", "impossible to compromise",
  "anonymous") unless the claim is precisely scoped and evidenced. Explain
  assumptions, adversary, and residual risk.
- In controversies, attribute positions and represent evidence fairly; do not
  convert opinion into fact or add false balance.
- Preserve canonical URLs, permanent links, feed GUIDs, copyright notices,
  license text, and author attribution. Do not add unsourced image credits.
- Keep content images fluid: use `max-width: 100%` and `height: auto`, never a
  fixed pixel width. Prefer the existing responsive classes over inline styles.
- Style semantic captions in `styles.css`: table `caption` elements are bold,
  centered headings above their tables; `figcaption` elements are centered,
  italic subheadings below their images. Keep these styles on the elements
  rather than adding presentational markup to page HTML.
- Use the article `nav.toc` and ordered-list markup for contents indexes on
  public pages such as `contact.html`, `contribute.html`, and `manifesto.html`.
  Link to existing section IDs to preserve deep links. On Contact, use
  `toc-level-3` for Group Rules so it appears under the SimpleX group.
- Let inline code wrap long tokens. Keep preformatted lines intact and confine
  horizontal scrolling to the code block within the main content panel.
- Respect the site license in `license.html`. Scripts and `styles.css` are
  separately ISC-like; do not relicense either. Content outside the site
  license needs an explicit `EXCEPTIONS:` notice as described in
  `contribute.html`.
- Keep SimpleX group invite links complete and verbatim. They use the
  `simplex:/contact#/` form with percent-encoded `smp` and `data` payloads;
  escape `&` as `&amp;` in HTML and never split the quoted URL value across
  lines when tidy wraps a tag. Update every reference to the same group,
  including the QR wrapper anchor on `contact.html`. Regenerate
  `images/simplex-qr.png` when requested. Preserve a four-module white quiet
  zone, strip metadata with `mat2 --inplace images/simplex-qr.png`, and decode
  the final image to verify that its URI matches the anchor.
- Keep the SimpleX group rules before the invitation and QR on
  `contact.html` so readers can see the eligibility and consent terms
  before choosing to join.
- Keep root-relative feed `<link>` and `<guid>` values. `t/integrity.t` rejects
  absolute feed URLs.

## Safety boundaries

- Never edit or regenerate `archive/cypherpunk-handbook.tar.gz`, `.sha256`,
  `.sig`, or `.pub` by hand. CI creates them; the signature covers the checksum,
  not the tarball.
- Do not edit `.github/workflows/archive.yml` or the LFS rule in
  `.gitattributes` unless explicitly asked. When archive membership is changed,
  preserve all triggers, signing steps and the fast-forward push, and keep repository-only
  documentation (all `*.md` files) and development files out of the tarball.
  Never run `git filter-repo`, force-push, or reproduce the signing step.
- Dependency pins in the archive workflow are the only routine exception, and
  only when a task explicitly authorizes it. Such a change must preserve the
  triggers, permissions, environment, secret handling, and the
  signing/archive/push steps. The toolchain is pinned for supply-chain
  integrity. The workflow checks the `signify`
  tag `v33` (`133c411404447c761b167be4118fc0dad01d30d4`). `clone_signify`
  clones that tag, then fails the attempt if `git rev-parse HEAD` differs from
  the pinned commit; keep the clearnet -> Tor -> `signify-openbsd` package
  fallback order. To update, confirm the release and peeled commit from
  upstream, change the version/commit values and their explanatory comment
  together, and do not reintroduce "latest tag" discovery.
- All three workflows pin `actions/checkout` to v7.0.1
  (`3d3c42e5aac5ba805825da76410c181273ba90b1`) by full commit SHA. Never
  restore a floating `@v4` tag; update the SHA and its version comment
  together and validate with `actionlint`.
- `zizmor` 1.32.0 must report zero findings in regular, pedantic and auditor
  modes. `archive.yml` declares `permissions: {}` at workflow level and grants
  `contents: write` only to the archive job, with an explanatory comment. Its
  `concurrency` group prevents overlapping archive runs. Do not move the write
  permission back to the workflow level or remove the job name.
- Do not install packages, change system configuration, use credentials, or
  run destructive tests. Do not run `--check-links-external` unless the task
  explicitly requires network access.
- Do not commit, amend, tag, or push unless the user asks.
- Do not revert, reformat, or delete preexisting changes. Start with
  `git status --short` and `git diff`; separate unrelated work from your own and
  report it.

## Skills

Load the matching skill before acting:

| Skill | Use when |
| --- | --- |
| [`security-article-review`](.agents/skills/security-article-review/SKILL.md) | Reviewing or editing security, privacy, or anonymity article content. |
| [`threat-model-and-fact-check`](.agents/skills/threat-model-and-fact-check/SKILL.md) | Verifying claims, sources, versions, or threat models. |
| [`handbook-site-generation`](.agents/skills/handbook-site-generation/SKILL.md) | Adding articles or regenerating feeds, sitemap, and index entries. |
| [`references-and-attribution`](.agents/skills/references-and-attribution/SKILL.md) | Adding citations, links, quotations, images, or license notices. |
| [`content-publishing-validation`](.agents/skills/content-publishing-validation/SKILL.md) | Running the pre-publication checks and reporting results. |

## References

- Contribution rules: `contribute.html`
- License: `license.html`
- Test suite: `t/`
- Validation tool: `scripts/validate-website.pl`
- Archive workflow: `.github/workflows/archive.yml`

## Audio conversion

Treat HTML arguments as local paths. Run media tools inside a private
workspace and publish the Ogg recording with a same-directory rename.
Keep the original output intact on failure. The publisher uses Perl core
modules. Exercise literal filenames and output replacement in `t/shell.t`.

## Security maintenance

Keep the private report link in `.github/SECURITY.md` and the issue chooser
aligned. Verify private reporting in GitHub before changing either link.
Review weekly Actions updates in `.github/dependabot.yml` against upstream
release tags and keep each full SHA and version comment in sync.
Keep the manual validation job within its 15-minute budget. Repeated
dispatches at the same commit supersede earlier validation runs.
Run `.github/workflows/shell-analysis.yml` manually after shell changes.
Check that it analyzes all tracked shell helpers including
`.github/scripts/check-archive-source.sh`. Its separate read-only job
installs Tidy and runs `prove t` with simulated media and link requests.
Verify the ShellCheck archive checksum when updating the tool. Only the
analysis job needs security event write access for SARIF uploads.

## Continuous Agent & Skills Maintenance

Every repository change MUST trigger an Agent & Skills Maintenance Review.
Agent instructions and skills are living repository artifacts. Before
completing any repository modification, review all applicable `AGENTS.md`
files, specialized agents, and `SKILL.md` files. Update the affected knowledge
artifacts to reflect the implementation, correct outdated instructions, and
incorporate reusable knowledge. A task is incomplete until knowledge
synchronization has been performed and validated. Never skip synchronization
silently or claim that unexecuted checks have passed.

After each change:

1. Identify and review the applicable agents and skills, even when no update
   initially appears necessary.
2. Update relevant operational guidance, reusable procedures, references,
   commands, and paths; remove stale or contradictory instructions.
3. Do not use whitespace-only, timestamp-only, empty, or otherwise cosmetic
   edits to satisfy synchronization. For a project change, at least one
   relevant knowledge artifact must receive a substantive update.
4. Run `perl scripts/validate-agent-knowledge.pl --scope worktree` and the
   applicable project checks. For a branch review, compare the base and head
   revisions with `--scope range --base BASE_SHA --head HEAD_SHA`.
5. Review the validator output and final diff, then report the synchronization
   result. Warnings require human review; a structural pass does not establish
   semantic relevance.

For validator output changes, check both the human and machine formats.
Keep control characters in file names escaped in terminal output and
preserve the original paths in decoded JSON. Neither rendering mode changes
the status or exit code. Include Unicode separators as well as ASCII
controls when checking this distinction.

Run the validator tests with
`prove tests/agent_knowledge_validator/test_validator.pl`.
The validator is read-only and uses Perl 5.14+ (JSON::PP core) and the standard library. It
must not be confused with project-specific validation or installation tools.
See [Agent Knowledge Validation Contract](docs/agent-knowledge-validation.md)
for AK001–AK006, JSON schema, exit codes, configuration, and maintenance rules.

All repositories must implement the same Agent Knowledge Validation CLI
contract, rule identifiers, output conventions and exit codes. Repository-
specific validations may extend the canonical behavior but must not silently
redefine it. Any change to the validator contract must be reflected in the
repository's agent instructions, related skills and tests.
