# Build a custom Frappe image

This repository includes a helper script that builds the official `layered`
Frappe image with the applications declared in an `apps.json` manifest. It
uses the upstream `images/layered/Containerfile`; it does not maintain a
separate image implementation.

## 1. Prepare the application manifest

Copy the example manifest and edit it:

```sh
cp apps.json.example apps.json
```

Add one object per app. Each object contains the Git repository URL and the
branch, tag, or ref to build:

```json
[
  {
    "url": "https://github.com/frappe/erpnext",
    "branch": "version-16"
  },
  {
    "url": "https://github.com/your-org/your-custom-app",
    "branch": "v1.2.0"
  }
]
```

Keep the Frappe framework and all apps on compatible release lines. Prefer
immutable release tags or commit refs for repeatable production builds.
Do not commit credentials or access tokens in repository URLs.

## 2. Build locally

The prerequisites are Docker with Buildx enabled and either `sha256sum` or
`shasum` available on the host.

```sh
bash scripts/build-custom-image.sh
```

By default, the script builds `codequity/erpnext:16` using
`images/layered/Containerfile` and loads the image into the local Docker
daemon. It passes `apps.json` as a BuildKit secret, not as a build argument.

## 3. Configure the build

The script can be configured using environment variables:

| Variable | Default | Description |
| --- | --- | --- |
| `IMAGE_NAME` | `codequity/erpnext` | Image repository/name |
| `IMAGE_TAG` | `16` | Image tag |
| `FRAPPE_BRANCH` | `version-16` | Frappe framework branch |
| `DOCKERFILE` | `images/layered/Containerfile` | Containerfile to build |
| `APPS_FILE` | `apps.json` | Application manifest path |
| `OUTPUT` | `load` | `load` into local Docker or `push` to the configured registry |
| `PLATFORM` | unset | Optional Buildx platform, e.g. `linux/amd64` |
| `CACHE_BUST` | manifest SHA-256 | Explicit cache key for fetching app sources |
| `FORCE_REFRESH` | `false` | Set to `true` to force a fresh source-install layer |

Examples:

```sh
# Build a v16 image with a different tag
IMAGE_TAG=16.1 bash scripts/build-custom-image.sh

# Build and push (authenticate with docker login first)
OUTPUT=push IMAGE_NAME=ghcr.io/codequity/erpnext IMAGE_TAG=16.0.1 \
  bash scripts/build-custom-image.sh

# Re-fetch moving branches even when apps.json has not changed
FORCE_REFRESH=true bash scripts/build-custom-image.sh

# Use the custom Containerfile instead of the layered one
DOCKERFILE=images/custom/Containerfile bash scripts/build-custom-image.sh
```

The manifest hash invalidates the cached app-install step when the app
definitions change. Docker does not include BuildKit secret contents in cache
keys, and a moving Git branch can change without the manifest changing. Use
`FORCE_REFRESH=true` (or set a unique `CACHE_BUST`) when you intentionally
need to fetch updated remote branch contents.

For private Git repositories, configure BuildKit SSH or Git authentication
secrets separately. Do not place credentials in `apps.json`, command-line
URLs, or build arguments.

## 4. Install apps on a site

Including an app in the image makes its code available in the bench; it does
not install the app into every site database. Install it when provisioning a
site, for example:

```sh
bench --site your-site install-app your_app
```

For an existing site, run the appropriate site migration after deploying the
new image:

```sh
bench --site your-site migrate
```

See the upstream [Frappe Docker build setup](https://github.com/frappe/frappe_docker/blob/main/docs/02-setup/02-build-setup.md) for the underlying image build options.


## 5. Configure the PWD stack at startup

The PWD Compose stack runs `scripts/configure-erpnext.sh` from its
`configurator` service. This is a runtime setup script, not an image build
script. It waits for MariaDB and Redis, writes the global Frappe connection
settings, fetches any app repositories missing from the bench, creates the
site if necessary, installs apps that are not already installed, and runs
site migration.

Prepare the runtime manifest before starting Compose:

```sh
cp apps.json.example apps.json
# Edit apps.json and replace the sample custom app with your real app.
docker compose -f pwd.yml up -d
```

Each manifest entry must have `url` and `branch`. You can optionally set
`name`; it must match the directory created by `bench get-app` and the Frappe
app module name. Keep the Git repository name and app module name aligned.
The example manifest includes ERPNext; add your custom app entries before
starting the stack. The manifest is mounted
read-only into the configurator container.

Set `DB_ROOT_PASSWORD`, `ADMIN_PASSWORD`, and `SITE_NAME` through the
environment (or a Compose `.env` file) rather than editing the script. The
defaults in this PWD example are for local development only.

The configurator is designed to be rerun: it skips app directories and site
creation that already exist, skips apps already installed on the site, and
runs migration on each successful configuration. It does not automatically
pull updates into an app directory that already exists. To update an app
branch, use a controlled update/rebuild workflow rather than deleting app
code from a live bench.

For private app repositories, configure Git authentication/SSH for the
configurator container; do not put tokens in `apps.json`.
