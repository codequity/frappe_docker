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

```sh
chmod +x build-and-start.sh
./build-and-start.sh
```

The script starts Docker when possible, waits for the daemon, verifies Buildx,
builds the official layered image using `apps.json` as a BuildKit secret, and
starts the PWD Compose stack with the locally built image. The manifest
SHA-256 is used as `CACHE_BUST`.

Optional variables: `IMAGE_NAME`, `IMAGE_TAG`, `FRAPPE_BRANCH`,
`APPS_FILE`, and `COMPOSE_FILE`.

## 3. Service-specific scripts

The Compose file keeps service definitions close to upstream PWD. Services
that need multi-step shell logic call separate root-level scripts:

- `configurator` runs `custom-config.sh`, which writes shared database,
  Redis, Socket.IO, and backend settings with `bench set-config`.
- `create-site` runs `create-site.sh`, which waits for the database and
  Redis services, waits for the shared bench configuration, and creates the
  default `frontend` site with ERPNext if it does not already exist.

Both scripts are mounted read-only into their respective one-shot services.
The site creation script retains the upstream PWD defaults: site `frontend`,
admin password `admin`, and database root password `admin`. Change these
before using the stack beyond local evaluation.

The layered image includes the apps listed in `apps.json`; the current
site-creation script explicitly installs ERPNext. It does not automatically
install every additional custom app into the site.

## 4. Access and updates

Open `http://localhost:8080` after the containers are ready.

Change app refs in `apps.json` and rerun `./build-and-start.sh` to rebuild
the image. For an existing site after updating the image, run:

```sh
docker compose -f pwd.yml exec backend bench --site frontend migrate
```

See the upstream
[Frappe Docker build setup](https://github.com/frappe/frappe_docker/blob/main/docs/02-setup/02-build-setup.md)
for complete build options and cache guidance.
