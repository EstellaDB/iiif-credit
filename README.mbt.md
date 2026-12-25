# IIIF Credit

Find the source of a painted image in a local IIIF Presentation 3 manifest. The report keeps the original canvas order, image and service identifiers, selectors, attribution statements and the JSON pointers needed to check them. Processing is offline. The tool never fetches a manifest, page, image or service.

## Run from the module root

With the MoonBit toolchain below on PATH, inspect the example or supply your own UTF-8 file.

    moon run --target native cmd/report -- fixtures/example.json
    moon run --target native cmd/report -- - < fixtures/example.json
    moon run --target native cmd/main

The first two commands produce `sample-report.json`. Replace the filename with a local path. With no arguments, `cmd/report` reads the example from disk. Use `--help` after `--` for usage. A report goes to stdout. Exit 0 means the supported extraction finished without warnings. Exit 1 means partial or rejected input with a JSON report. Exit 2 means a usage, file or UTF-8 error on stderr.

`cmd/main` is a fixed demonstration on Native, JS and Wasm. It prints the example's first credit (`selected-credit.json`). The native file command uses the MoonBit core filesystem and standard streams.

In this example the first image has its own rights statement. The second has only a Manifest declaration. Compare `image_rights_declared` on the two credits before reading their `claims`.

## Use the library

For local development, list this module and your consumer in a common `moon.work`. Add `import { "EstellaDB/iiif-credit@0.3.1" }` to the consumer's `moon.mod` and `import { "EstellaDB/iiif-credit" @credit }` to its `moon.pkg`. See [Moon workspaces](https://docs.moonbitlang.com/en/latest/toolchain/moon/workspace.html).

    let proof = @credit.inspect_json(source)
    for credit in proof.credits {
      println(credit.image_id)
    }
    for warning in proof.warnings {
      println(warning)
    }

Check `proof.status` before using any records. `inspect_json(String) -> Proof` rejects duplicate keys and preserves JSON number spellings in serialized evidence. `inspect_json_report(String) -> String` returns formatted JSON. `inspect_manifest(Json) -> Proof` accepts a parsed value and cannot recover duplicate keys or number spellings lost upstream. See `api_smoke/api_test.mbt` for a caller in another package.

### Reading the evidence

* `inspected` covers supported extraction checks only. `partial_review_required` can include recoverable records alongside skipped ones. Other statuses are `invalid_json`, `unsupported_depth`, `malformed_manifest`, `malformed_context`, `unsupported_resource_type`, `unsupported_version:2` and `unsupported_version:unknown`.
* `canvas_index` is the original zero-based Manifest position. Invalid and duplicate canvas IDs are skipped with warnings. Image alternatives share a `choice_group`. A credit describes a candidate. The tool cannot know which alternative a viewer picked.
* The annotation `target` refers to the canvas. `body_path`, `body_resource_id`, `image_path`, `image_id` and `source_selector` distinguish a SpecificResource from its source. A string source with an ImageApiSelector can identify an abstract image. The tool keeps the URI as supplied and never generates a crop URL. Selector parameters are checked for nonempty strings only. Rendering, geometry and service capabilities are outside scope.
* `image_service_ids` lists unique IDs. `image_services` keeps individual references, including legacy aliases. A matching top-level `services` entry can supply the profile. `path` points to the inline reference and `profile_path`, when present, identifies the actual profile. Conflicts trigger review. Authentication and search services are excluded.
* Each claim has a level, property, JSON pointer and raw value. The report collects `rights`, `requiredStatement`, `provider` and `metadata` along supported image paths, including referenced image services. Preserve the scope of every claim. Show applicable required statements when displaying resources. Check source records directly for unsupported or skipped resources.

### Rights and safety

No status grants permission. `rights_status` summarizes the shape of rights values across all collected levels. A Manifest declaration may cover its JSON alone. `image_rights_declared` indicates the presence of the image property even when malformed.

| Value | Interpretation |
| --- | --- |
| `not_declared` | No scoped rights property. No conclusion about public domain. |
| `declared_review_required` | Recognized machine identifiers only. Check the applicable scope and terms. |
| `unverified_declaration_review_required` | At least one unfamiliar HTTP(S) link, including possible extensions. |
| `malformed_declaration_review_required` | At least one unsupported or malformed URI or non-string value. |

The conservative list covers the HTTP identifiers for six standard CC license families from 2.0, 2.5, 3.0 and 4.0, CC0 and the Public Domain Mark 1.0, and RightsStatements.org 1.0. Other URLs, including HTTPS display links, remain intact for review. No network validation or license reconciliation occurs.

This extractor handles inline painting annotations with direct images, one level of Choice and supported SpecificResource bodies. It skips external pages, nested choices, non-image bodies and unsupported selectors with warnings. It does not perform JSON-LD expansion or complete IIIF, language tag or HTML validation. Treat all strings and links as untrusted. Display plain text or sanitize markup. Never auto-open URLs. Reports may include sensitive metadata. The input limit is 128 nested containers. Use process memory and size limits for large untrusted inputs because the entire input is read and shared claims repeat per credit.

## Reproduce the checks

Tested with `moon 0.1.20261218` and `moonc v1.0.0-rc3+59b6157b9`. The Linux x86_64 installer downloads that exact compiler and core release over HTTPS, verifies both SHA-256 sums and needs an unused absolute directory with an existing parent.

    export MOON_TOOLCHAIN_ROOT="$(mktemp -d)/moon"
    bash scripts/install-ci-toolchain.sh
    export MOON_HOME="$MOON_TOOLCHAIN_ROOT"
    export PATH="$MOON_HOME/bin:$PATH"
    CHECK_PACKAGE=1 bash scripts/test-local.sh

Use Bash, curl, tar, sha256sum, a native C toolchain, Node.js and Python 3. The test script checks formatting, warnings, three backend builds and tests, public API consistency, example outputs, native CLI behavior and the local module ZIP. No registry publication is involved. With an installed toolchain, run just `moon test --target native`, `moon test --target js` or `moon test --target wasm` for library tests.

## References and license

[Presentation 3.0](https://iiif.io/api/presentation/3.0/), [IIIF selector registry](https://iiif.io/api/registry/selectors/), [Web Annotation](https://www.w3.org/TR/annotation-model/), [spatial region recipe](https://iiif.io/api/cookbook/recipe/0299-region/) and [rights recipe](https://iiif.io/api/cookbook/recipe/0008-rights/).

Developed with AI assistance. The MIT license covers this code and its invented examples. External manifests and images retain their own terms.
