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

See the upstream [Frappe Docker build setup](https://github.com/frappe/frappe_docker/blob/main/docs/02-setup/02-build-setup.md)
for the underlying image build options.
