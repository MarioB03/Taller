# Publicar una versión

Guía para quien publica versiones de Taller. Para compilar y mandar cambios basta con
[CONTRIBUTING.md](../CONTRIBUTING.md).

## Ramas

El trabajo se junta en la rama `develop`; `main` es lo publicado. Para sacar una versión se lleva
`develop` a `main` y se publica desde ahí:

```sh
git checkout main && git pull
git merge develop
git push
scripts/release.sh 1.9
```

Al terminar, el script deja `develop` al nivel de `main` para seguir trabajando sobre la versión
recién publicada.

## Qué hace `release.sh`

Desde `main`, limpio y al día: sube la versión en `project.yml`, pasa los tests, compila en
Release (universal), firma la actualización y crea la release en GitHub con `Taller.zip` y
`appcast.xml`. Quien tiene Taller instalada la recibe sola.

| Opción | Para qué |
|---|---|
| `--dry-run` | Lo hace todo menos el commit, el push y la release: sirve para ver las notas. |
| `--notas fichero.md` | Usa tus notas (una lista con `- `) en vez de las generadas. Por defecto salen de los commits `feat:` y `fix:` desde la versión anterior. |
| `--reanudar` | Si falló al crear la release con la versión ya subida a `main`: `scripts/release.sh 1.9 --reanudar`. |

## Clave de Sparkle

Las actualizaciones van firmadas con una clave EdDSA de [Sparkle](https://sparkle-project.org): la
pública está en `project.yml` (`SPARKLE_PUBLIC_KEY`) y la privada, en el llavero de quien publica
(se creó con `generate_keys`, que viene con el paquete de Sparkle).

> [!CAUTION]
> Guarda una copia de la clave privada fuera del repo (`generate_keys -x fichero`). Si se pierde,
> las instalaciones existentes no aceptan más actualizaciones y hay que reinstalar con
> `scripts/get.sh`.

## Certificado de firma

La app se firma con un certificado autofirmado, `Taller (firma local)`, que vive en el llavero de
quien publica. Siempre debe ser el mismo: con otro, macOS ve una app distinta y vuelve a pedir los
permisos de Automatización a quien actualice. Se crea una vez y deja una copia con contraseña:

```sh
scripts/crear-certificado.sh ~/taller-firma.p12
```

Guarda esa copia junto a la de la clave de Sparkle, nunca en el repo. En otro Mac:

```sh
scripts/crear-certificado.sh --importar ~/taller-firma.p12
```

`release.sh` no publica sin el certificado; `install.sh` lo usa si lo tienes y, si no, deja la
firma ad-hoc de Xcode.
