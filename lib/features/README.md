# features/

One folder per feature, each split into the layers of the implementation
design (lightweight hexagonal):

```
features/<feature>/
  domain/        values and rules — plain Dart, no Flutter, no SDKs
  application/   use cases that combine ports — plain Dart, no Riverpod
  ports/         abstract classes the domain needs from the outside world
  adapters/      implementations of the ports (Drift, Firebase, ML Kit, web)
  ui/            screens, widgets and screen controllers
```

Allowed dependencies (checked by `dart run tool/check_imports.dart` in CI):

| From | May use |
| --- | --- |
| domain | `core/`, domain |
| ports | `core/`, domain, ports |
| application | `core/`, domain, ports, application |
| adapters | `core/`, domain, ports, its own adapters, SDKs, legacy code |
| ui | anything but adapters; `app/` (composition root) |
| another feature | only its domain and ports |

Every port has an in-memory fake under `test/fakes/`, and adapters pass the
same contract tests as their fakes (`test/contracts/`). Code outside `core/`,
`features/` and `app/` is the prototype's legacy layout, moved in phase by
phase.
