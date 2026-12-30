# Contributing to `demo-debezium`

Thanks for your interest in contributing.

## Set Up the Project

Follow the [QuickStart](README.md#quickstart) to start the cluster. To change the portal or a dashboard, also install [Node.js](https://nodejs.org/) 24 or later and [uv](https://docs.astral.sh/uv/).

## Check Your Change

Run the checks for the part that you changed:

| Change | Command |
|---|---|
| Portal | `cd portal && npm ci && npm run build` |
| Dashboards | `make dashboards`, and then `make dashboards-check` |
| Manifests, scripts, or the Makefile | `make deploy`, and then `make status` |

## Submit a Change

1. For anything bigger than a small fix, open an issue first, so that we can agree on the approach.
2. Fork the repository, and create a branch.
3. Write commit messages in the [Conventional Commits](https://www.conventionalcommits.org/) style, such as `feat:`, `fix:`, or `docs:`.
4. Open a pull request against `main`, and fill in the template.

## Code of Conduct

This project follows the [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you agree to uphold it.

## License

By contributing, you agree that your contributions are licensed under the project's [license](LICENSE).
