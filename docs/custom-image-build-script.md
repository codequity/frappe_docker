# Build and run a custom Frappe image

This setup uses the official Frappe Docker layered-image build process and
upstream `images/layered/Containerfile`. Custom apps are defined in the
root-level `apps.json` manifest and baked into the image.

## 1. Define the apps

```sh
cp apps.json.example apps.json
```

Add each app repository and compatible branch, tag, or commit:

```json
[
  {
    "url": "https://github.com/frappe/erpnext",
    "branch": "version-16"
  },
  {
    "url": "https://github.com/your-org/your-custom-app",
    "branch": "version-16"
  }
]
```

Keep app versions compatible with Frappe. Prefer immutable tags or commit
SHAs for repeatable builds. Do not put credentials in repository URLs.

## 2. Build and start with one command

Make the helper executable and run it:

```sh
chmod +x build-and-start.sh
./build-and-start.sh
```

The script:
- Starts Docker Desktop on macOS or attempts to start the Docker service on
  Linux when the daemon is not running.
- Waits for the Docker daemon and verifies Buildx.
- Builds the official layered image using `apps.json` as a BuildKit secret.
- Uses the manifest SHA-256 as `CACHE_BUST` so changing app definitions
  invalidates the relevant build layer.
- Starts the PWD Compose stack with the locally built image.

Optional environment variables:

| Variable | Default | Purpose |
| --- | --- | --- |
| `IMAGE_NAME` | `codequity/erpnext` | Image repository/name |
| `IMAGE_TAG` | `16` | Image tag |
| `FRAPPE_BRANCH` | `version-16` | Frappe branch |
| `APPS_FILE` | `apps.json` | App manifest |
| `COMPOSE_FILE` | `pwd.yml` | Compose file |

For example:

```sh
IMAGE_TAG=16.0.1 ./build-and-start.sh
```

For a moving Git branch, change the cache key when you intentionally want to
fetch its latest commit even though `apps.json` has not changed. You can do
this by adding a unique `CACHE_BUST` override to the build command; the helper
currently derives it from the manifest.

## 3. Custom bench configuration

The Compose `configurator` service mounts and runs the root-level
`custom-config.sh`. This script contains the Frappe `bench set-config`
commands for database, Redis, Socket.IO, and backend settings. Keeping these
commands in one script makes the configuration easier to read and maintain.

The `create-site` service waits for the configurator, creates the site if it
does not exist, installs custom apps already present in the image, and runs
`bench migrate`.

## 4. Environment and access

The PWD stack defaults are intended for local evaluation. Set secure values
before using it beyond local development:

```sh
DB_ROOT_PASSWORD=change-this
ADMIN_PASSWORD=change-this
SITE_NAME=frontend
```

You can place these in a local `.env` file. Open the application at
`http://localhost:8080` after the containers are ready.

## 5. Updating apps

Change app refs in `apps.json` and rerun:

```sh
./build-and-start.sh
```

The Compose stack does not mount a separate `apps` volume over the app
directory, so code baked into the image remains visible to every Frappe
service. Existing sites are migrated by the create-site setup service when
that service is recreated. For an already-running site after an image update,
run:

```sh
docker compose -f pwd.yml exec backend bench --site frontend migrate
```

See the upstream
[Frappe Docker build setup](https://github.com/frappe/frappe_docker/blob/main/docs/02-setup/02-build-setup.md)
for the complete build options and cache guidance.
