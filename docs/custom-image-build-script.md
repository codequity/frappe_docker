# Build and run a custom Frappe image

This setup uses the official Frappe Docker layered-image build process and
upstream `images/layered/Containerfile`. Custom apps are defined in the
root-level `apps.json` manifest and baked into the image.

## 1. Define the apps

```sh
cp apps.json.example apps.json
```

Add each app repository and compatible branch, tag, or commit to `apps.json`.
Keep app versions compatible with Frappe and prefer immutable tags or commit
SHAs for repeatable builds.

## 2. Build and start with one command

All helper scripts are organized under `scripts/`. Run the build helper from
the repository root:

```sh
chmod +x scripts/build-and-start.sh
./scripts/build-and-start.sh
```

The script starts Docker when possible, waits for the daemon, verifies Buildx,
builds the official layered image using `apps.json` as a BuildKit secret, and
starts the PWD Compose stack with the locally built image. The manifest
SHA-256 is used as `CACHE_BUST`.

Optional variables: `IMAGE_NAME`, `IMAGE_TAG`, `FRAPPE_BRANCH`,
`APPS_FILE`, and `COMPOSE_FILE`. Dependency downloads use a 300-second
HTTP timeout, 10 retries, and 4 concurrent downloads by default. Override
these with `UV_HTTP_TIMEOUT`, `UV_HTTP_RETRIES`, and
`UV_CONCURRENT_DOWNLOADS` if your network requires different settings.

## 3. Service-specific scripts

The Compose file keeps service definitions close to upstream PWD. Setup logic
is kept in separate scripts under `scripts/`:

- `configurator` runs `scripts/custom-config.sh` to write shared database,
  Redis, Socket.IO, and backend settings with `bench set-config`.
- `create-site` runs `scripts/create-site.sh` to wait for the database and
  Redis services and create the default `frontend` site with ERPNext if it
  does not already exist.

Both scripts are mounted read-only into their respective one-shot services.
The site creation script retains local PWD defaults: site `frontend`, admin
password `admin`, and database root password `admin`. Change these before
using the stack beyond local evaluation.

The layered image includes apps listed in `apps.json`; the site-creation
script explicitly installs ERPNext. Additional custom apps are not
automatically installed into the site.

## 4. Access and updates

Open `http://localhost:8080` after the containers are ready.

Change app refs in `apps.json` and rerun `./scripts/build-and-start.sh` to
rebuild the image. For an existing site after updating the image, run:

```sh
docker compose -f pwd.yml exec backend bench --site frontend migrate
```

See the upstream
[Frappe Docker build setup](https://github.com/frappe/frappe_docker/blob/main/docs/02-setup/02-build-setup.md)
for complete build options and cache guidance.
