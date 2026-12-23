# Warning: several rules report success without doing the work (v1.1.0, v1.1.1, and main until the fix)

A plain text file is reported as a valid WebAssembly file:

    ✅ WASM file is valid

A component that never left the machine is reported as published:

    Component published to localhost:1/nobody/x:v1

Both commands succeed. No attacker is involved: every target that uses the rules as described here is affected.

| Rule | What it does in v1.1.0, v1.1.1 and on main until the fix |
|---|---|
| `wasm_validate` | Always reports a valid file. With `verify_signature = True` it always reports `Signature verification PASSED`, also for an unsigned file. |
| `wasm_test` | Always passes. It does not open the file. |
| `wasm_run` | Does not run the file. It writes wasmtime's version to its output. |
| `wasm_component_publish`, `wasm_component_oci_publish` | Publishes nothing. `bazel run` reports `Component published`. `bazel build` writes `"status": "success"` to the result file, and `"component_signed": true` with `sign_component = True`, although nothing is signed. |
| `wasm_component_multi_arch_publish` with two or more architectures | Publishes nothing and reports `All architectures published successfully!`. |
| `wasm_component_secure_publish` | Publishes nothing and signs nothing. `bazel run` reports `All security checks passed`, and skips the file check if `wasm-tools` is not installed on the machine. With `force_signing = True`, `bazel build` still succeeds, but `bazel run` stops with an error. |
| `wasm_security_policy` with `registry_policies` or `component_policies` | These two options have no effect: for a registry marked `required`, `wasm_component_secure_publish` still reports `Signing required: False`. |
| `wasm_component_from_oci` with `verify_signature = True` | Checks no signature for a `vendored_component`, or when `public_key` is missing. With a registry and a `public_key`, the build stops with an error. |
| `wasm_component_from_oci` with `digest` and `image_ref` | Ignores the digest and downloads what `image_ref` names. With `registry`, `namespace` and `component_name` instead of `image_ref`, the digest works. |
| `wac_compose_with_oci`, `wac_microservices_app`, `wac_distributed_system` with `verify_signatures = True` | Checks no signature when `public_key` is missing. |
| `rust_wasm_component`, `rust_wasm_component_bindgen`, `go_wasm_component`, `cpp_component` with `validate_wit = True` | Checks only that the file is valid WebAssembly. It does not compare the exports with the WIT file: a component without the required export passes. |
| `go_wasm_component_test` | Reports `WASI Preview 2: ✅ Compatible` and `Format: WebAssembly Component Model` also for a plain Preview 1 module. For this it only searches the file for the text `wasi`. |
| `wit_deps_check` | Does not fail. It reports `Basic dependency check completed` also when a package is missing or the WIT file is broken. |
| `wit_package` with `sha256` | Does not check the checksum. |
| `enhanced_oci_annotations`, `wasm_component_oci_metadata_mapper` with `compliance_tags` | Marks every tag you name as `verified`, for example `com.wasm.compliance.soc2=verified`. Nothing is verified. |

`wkg_push`, `wkg_publish`, `wkg_multi_registry_publish`, and `wasm_component_multi_arch_publish` with one architecture, do not work in these versions either, but in our tests they stopped with an error. After such an error, check the registry: the upload itself may have worked.

We found these cases by reading the code, and did not test them: the row with `wac_compose_with_oci`; `wasm_component_from_oci` with a registry and a `public_key`; `component_policies`; `validate_wit` for `go_wasm_component`, `cpp_component` and `rust_wasm_component_bindgen`; `sha256` for a package that is downloaded; `wasm_component_oci_metadata_mapper`; and an upload that works although the rule stops with an error. Everything else in the table is tested on macOS (arm64).

Of these cases, v1.0.0 has only `wit_deps_check`. If `jq` is installed, it reports `All dependencies are properly declared!` there, even directly below a list of missing packages. `wasm_validate` in v1.0.0 is not affected.

This list is not complete. For any other rule that reports a check, a signature or a publication, check the result yourself.

## What to do today

Do not rely on a success message from these rules. Do the work yourself, outside the rules, and check the exit code, not the output: 0 means passed.

Is the file valid WebAssembly? This also checks the file header.

    wasm-tools validate component.wasm

A valid file is not necessarily a component: this command also accepts plain modules and WebAssembly written as text.

Is the file signed with this key?

    wsc verify -i component.wasm -K public.key

For a signature in a separate file (use the file without an embedded signature):

    wsc verify -i component.wasm -K public.key -S component.sig

With wsc 0.12.0 or later, `wsc verify -i component.wasm -K public.key` (add `-S component.sig` for a separate signature) exits with 0 only if the component's content after the 8-byte file header is unchanged since it was signed with that key. It does not tell you which file or version you have, and it does not check signatures of components inside.

Get the tools from https://github.com/bytecodealliance/wasm-tools/releases and https://github.com/pulseengine/sigil/releases. We tested wasm-tools 1.264.0 and wsc 0.13.1 on macOS (arm64), each with good and bad files.

Has the component arrived at the registry? Download it and compare it with your file.

    wkg oci pull registry.example.com/namespace/name:tag -o received.wasm
    cmp component.wasm received.wasm

Use a new name for `received.wasm`, so that you do not compare an old download. Both commands must exit with 0. If the component is not there, `wkg` exits with 1. If the registry has another version, `cmp` exits with 1. To publish it yourself:

    wkg oci push registry.example.com/namespace/name:tag component.wasm

We tested these three commands with wkg 0.15.0 and a local registry (olareg), with `--insecure` because it has no TLS: with the component there, with it missing, and with another version there. Get wkg from https://github.com/bytecodealliance/wasm-pkg-tools/releases.

If a file passed, or a component counts as published, only because of these rules, check it again.

A fixed version is in preparation. With it, tests and builds can turn red, because the work was not done before.
