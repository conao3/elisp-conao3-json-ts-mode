# AGENTS.md

`conao3-json-ts-mode` is an Emacs Lisp package: a JSON major mode using tree-sitter.

## Layout

- `conao3-json-ts-mode.el`: the package.
- `conao3-json-ts-mode-tests.el`: tests written with cort. The test file does not provide a feature, as MELPA requires.
- `Keg`: package recipe and development dependencies for keg.
- `Makefile`: the build, lint, test, and check targets.
- `.github/workflows/test.yml`: runs `make check` on every Emacs version in the matrix.

## Verification

```sh
make check
```

`make check` runs `keg lint` and the cort tests. CI runs the same target. It requires Emacs, keg, GNU Make, Git, and a C compiler that can link shared libraries (on NixOS, `nix shell nixpkgs#gcc --command make check`).

The tests use the real grammar, https://github.com/conao3/tree-sitter-conao3-json, at the commit in `conao3-json-ts-mode-grammar-revision`. The first run fetches and compiles it into `.keg/grammar/<commit>`, and later runs reuse that library.

## Conventions

- Prefix every symbol with `conao3-json-ts-mode-`; private symbols use `conao3-json-ts-mode--`.
- To update the grammar, change `conao3-json-ts-mode-grammar-revision` to the new commit and run `make check`.
- Keep the code working on Emacs 29: its `treesit-install-language-grammar` takes only the language, and its `treesit-language-source-alist` takes a tag or a branch but not a commit.
- Keep the lower major version of `Package-Requires` in the CI matrix.
- When a workflow or a `uses:` line changes, run `gh actions-lock` and commit `.github/workflows/actions.lock` together with the workflow.
