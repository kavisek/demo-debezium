# Security Policy

## Report a Vulnerability

Don't open a public issue for a security problem. Report it privately through GitHub instead: go to the **Security** tab of this repository, and then click **Report a vulnerability**. Include the steps to reproduce the problem and the impact that you expect.

This is a personal project, so responses are on a best-effort basis.

## Supported Versions

Only the latest commit on `main` receives security fixes.

## Known Limitations

This project is for local use only. The following settings are intentional, and aren't vulnerabilities:

- The credentials in the repository are public defaults.
- Argo CD and Grafana give every visitor administrator access.
- Services use plain HTTP. The kind cluster binds them to `127.0.0.1`.

Don't run these manifests on a shared cluster.
