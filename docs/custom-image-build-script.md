# Build and run a custom Frappe image

This repository follows the official `frappe_docker` image build process.
Custom apps are installed into the image at build time using the root-level
`apps.json` manifest and the upstream `images/layered/Containerfile`.
The Compose stack then configures the bench and creates the site using the
same inline configurator/create-site pattern as the official PWD setup.

## 1. Define the apps

Copy the example manifest:

```sh
cp apps.json.example apps.json
```

Add each app repository and its compatible branch, tag, or commit:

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

Keep all apps compatible with the selected Frappe version. Prefer immutable
tags or commit SHAs for reproducible production builds. Do not put credentials
in repository URLs or commit private tokens.

## 2. Build using the official layered image

Run the upstream build command from the repository root:

```sh
docker buildx build \
  --build-arg=FRAPPE_PATH=https://github.com/frappe/frappe \
  --build-arg=FRAPPE_BRANCH=version-16 \
  --build-arg=CACHE_BUST="$(sha256sum apps.json | awk '{print $1}')" \
  --secret=id=apps_json,src=apps.json \
  --tag=codequity/erpnext:16 \
  --file=images/layered/Containerfile \
  --load .
```

The official Containerfile and prebuilt Frappe base/build images are used
directly. There is no custom Containerfile or build wrapper to maintain.
BuildKit passes `apps.json` as a secret, not a build argument.

The manifest hash invalidates the app-install build layer when the manifest
changes. If you use a moving branch and want to fetch its latest commit without
changing the manifest, supply a new `CACHE_BUST` value.

For private repositories, configure BuildKit SSH or Git authentication secrets
separately.

## 3. Start the PWD stack

Use the locally built image:

```sh
CUSTOM_IMAGE=codequity/erpnext:16 \
DB_ROOT_PASSWORD=change-this \
ADMIN_PASSWORD=change-this \
docker compose -f pwd.yml up -d
```

You can put these values in a local `.env` file instead. The default
passwords in `pwd.yml` are intended only for local evaluation.

The `configurator` service writes the shared Frappe database and Redis
settings. The `create-site` service waits for those settings and creates the
site with ERPNext installed. Custom apps included in the image are automatically installed on the site
by the `create-site` service (excluding the core `frappe` and `erpnext`
apps, which are handled by site creation). The service also runs
`bench migrate` after app installation.

## 4. Updating apps

Rebuild the image after changing app refs in `apps.json`, then recreate the
Frappe services with the new image and run site migrations:

```sh
docker compose -f pwd.yml up -d
docker compose -f pwd.yml exec backend bench --site frontend migrate
```

App code is immutable in the image. The Compose stack deliberately does not
mount a separate `apps` volume over `/home/frappe/frappe-bench/apps`, because
that would hide the app code installed during the image build.

See the upstream
[Frappe Docker build setup](https://github.com/frappe/frappe_docker/blob/main/docs/02-setup/02-build-setup.md)
for the complete build options and cache guidance.
