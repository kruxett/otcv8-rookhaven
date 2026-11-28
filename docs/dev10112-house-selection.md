# DEV10112: Cyclopedia house selection

Published on DEV on 28 November 2026. Native mouse clicks pass a position after
self; the old direct callback mistook it for the internal hydrated flag. Rows
now forward only the widget, and the selected border is reapplied on detail
responses and list reconstruction. No layout or house transaction changes.

Runtime client source: `38abf2fb`; server pin-only source: `4b55c431`.
Deployment `e4d46051-3bc2-4358-8bde-17569ffcfe12` completed SUCCEEDED through the
normal warning, shutdown, backup, atomic client publication and restart flow.
Server EXE, runtime config, deployment engine and PROD artifacts were unchanged.
Client checksum enforcement is enabled; the passive QA overlay is disabled.

Verification:
- Real house-controller LuaJIT regression covers native click arguments,
  exclusive selection, detail responses, hydrated reconstruction without another
  request, refresh, repeated click, switch back, missing-selection page fallback
  and empty lists. Original source and a click-only partial fix both fail.
- Protected retail archive passed native resource verification; 717 resources
  match source/bytecode, including the changed house controller.
- The public updater offers 10112 to 10111 and reports 10112 up to date. Public
  EXE and data downloads match the staged SHA256 hashes.
- Live source/pins, six published artifacts, process/listeners, schema version,
  runtime flags and preserved PROD/config/engine were checked after deployment.

A native GUI house-selection check and a full GUI updater/restart smoke were not
run for this release; Marcus will test the updated client. Do not describe the
controller or archive checks as visual gameplay verification.

Evidence: `out/house-selection-dev-20261128/`, especially `release-result.json`,
`client-export-validation.json`, `public-updater-check.json` and
`final-remote-verification.json`. Publication initially stopped safely at the disk
space preflight. About 2 GB of verified duplicate build intermediates were removed
before retry; published client ZIPs and database backups were retained.
