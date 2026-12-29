# The folder of an archive

With `archive`, `folder` names the directory the archive was packed from, so the package page can link to it. It is relative to the workspace, not to `path`, and needs rtly 0.20.0 or newer. Without `archive` it is not used, since rtly takes the folder from `path`. A folder that cannot be used only warns, and the archive is published without it.

```yaml
with:
  archive: dist/archive.tar.gz
  folder: libs/hex
```
