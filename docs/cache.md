# Cache

On `ubuntu-latest`, a package with 4 properties took 9 min 27 s with no cache. A rerun with the cache took 1 min 37 s.

The cache is keyed on the compiler, the Bazel version and `rtly.lock`. A project with no `rtly.lock` gets a new cache each week. Only a push or a manual run on the default branch saves it, so keep the `push` trigger in the [prove workflow](../README.md#prove-pull-requests). One entry is about 2.2 GB of the 10 GB GitHub gives a repository. `cache: false` turns it off.
