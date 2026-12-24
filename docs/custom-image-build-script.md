# Build and run a custom Frappe image

This setup uses the official Frappe Docker layered-image build process and
upstream `images/layered/Containerfile`. Applications are defined in the
root-level `apps.json` manifest and baked into the image.

## 1. Define the apps

The checked-in `apps.json` contains these app sources:

| App | Repository branch | Frappe app name |
| --- | --- | --- |
| ERPNext | `frappe/erpnext:version-16` | `erpnext` |
| Solvronix Desk | `Solvronix/Solvronix-Desk:main` | `solvronix_desk` |
| India Compliance | `resilient-tech/india-compliance:version-16` | `india_compliance` |
| DemoGen | `thava/erpnext_demo_gen:main` | `erpnext_demo_gen` |

The India Compliance v16 branch declares Frappe and ERPNext v16 compatibility.
DemoGen's README requires Frappe and ERPNext v16. DemoGen also requires India
Compliance for Indian demo generation.

## 2. Build and start with one command

All helper scripts are organized under `scripts/`. Run the helper from the
repository root:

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

## 3. Service-specific scripts and app installation

The Compose file keeps service definitions close to upstream PWD. Setup logic
is in separate scripts under `scripts/`:

- `configurator` runs `scripts/custom-config.sh` for database, Redis,
  Socket.IO, and backend settings.
- `create-site` runs `scripts/create-site.sh` to wait for dependencies,
  create the site if absent, and install bundled applications.

The site script installs apps in dependency order:
1. ERPNext is installed during site creation.
2. `solvronix_desk`
3. `india_compliance`
4. `erpnext_demo_gen`

It checks `bench list-apps` before each install, so rerunning the setup skips
apps that are already installed. For an existing site, it installs missing
apps without recreating the site.

**DemoGen country guidance:** DemoGen requires India Compliance for Indian
demos. Its README advises using a separate site without India Compliance for
US, UAE, and Germany demos because India Compliance validates shared parties
and items site-wide. This default stack includes India Compliance and is
therefore intended for the India use case.

PWD defaults are site `frontend`, admin password `admin`, and database root
password `admin`. Override `SITE_NAME`, `ADMIN_PASSWORD`, and
`DB_ROOT_PASSWORD` in the Compose environment before using beyond local
evaluation. Do not use the defaults in a production environment.

## 4. Access and DemoGen usage

Open `http://localhost:8080` after the containers are ready. DemoGen is
available in the Desk apps screen or at `/desk/demo-gen`.

For an India-configured site:

```sh
docker compose -f pwd.yml exec backend bench --site frontend demo-gen install --country IN --size small
docker compose -f pwd.yml exec backend bench --site frontend demo-gen verify
```

Remove generated demo data when finished:

```sh
docker compose -f pwd.yml exec backend bench --site frontend demo-gen uninstall
```

DemoGen uninstall removes the generated demo company and its data, including
transactions manually added to that demo company. Review upstream DemoGen
documentation before using it on a site with important data.

## 5. Updating apps

Change app refs in `apps.json` and rerun `./scripts/build-and-start.sh`.
The manifest hash invalidates the relevant build layer. For an existing site
after updating app code, recreate the one-shot setup service to install any
missing bundled apps, then migrate:

```sh
docker compose -f pwd.yml up -d --force-recreate create-site
docker compose -f pwd.yml exec backend bench --site frontend migrate
```

See the upstream
[Frappe Docker build setup](https://github.com/frappe/frappe_docker/blob/main/docs/02-setup/02-build-setup.md)
for complete build options and cache guidance.
