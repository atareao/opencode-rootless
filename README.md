# opencode-rootless

OpenCode dentro de un contenedor Podman rootless, con el taller completo:
Rust, Node 24, pnpm 12 y git. Pensado para trabajar con un agente de código
sin darle las llaves de casa: manos sí, llaves no.

La imagen es pública, solo amd64, y se actualiza sola: un workflow diario
comprueba si hay una versión nueva de OpenCode, construye la imagen, la
prueba y solo si pasa la publica en GHCR. Si algo falla, no se publica nada.

```
ghcr.io/atareao/opencode-rootless:latest    # siempre la última buena
ghcr.io/atareao/opencode-rootless:2.6.6     # una versión exacta de OpenCode
```

Dentro lleva (versiones fijadas en el `Containerfile`):

| Pieza    | Versión | Para qué                                  |
|----------|---------|-------------------------------------------|
| OpenCode | 2.6.6   | el agente (línea 2.x)                     |
| Rust     | 1.100.1 | backend (cargo, rustc, clippy, rustfmt)   |
| Node     | 24.24.0 | front React + Ant Design                  |
| pnpm     | 12.30.1 | dependencias del front                    |
| git      | Debian  | lo de siempre                             |

Sin secretos y sin configuración personal dentro de la imagen. Todo lo
tuyo —carpeta de trabajo, configuración de OpenCode, claves de modelos—
entra por volúmenes y variables de entorno en tiempo de ejecución.

## Uso rápido (TUI)

```bash
mkdir -p ~/trabajo
podman run --rm -it \
  --userns=keep-id \
  -v ~/trabajo:/workspace:Z \
  -v opencode-config:/home/dev/.config/opencode:Z \
  -v opencode-data:/home/dev/.local/share/opencode:Z \
  ghcr.io/atareao/opencode-rootless:latest
```

Esto arranca la TUI de OpenCode con solo tu carpeta de trabajo montada.
Sin red especial: el contenedor sale a internet como cualquier otro. Para
la habitación cerrada de verdad, sigue leyendo.

## ¿Y las skills que voy añadiendo?

Las skills **no viven en la imagen**: la imagen es genérica y desechable,
se reconstruye con cada versión nueva de OpenCode, y todo lo que estuviera
cocinado dentro se perdería en la siguiente actualización. Viven fuera, en
dos sitios según de quién sean:

- **Tus skills personales**, en el volumen de configuración
  (`opencode-config`, montado en `/home/dev/.config/opencode`). Añades una
  skill hoy, mañana la imagen se actualiza y el contenedor se recrea, y tus
  skills siguen ahí, intactas. El volumen es tuyo; la imagen, no.
- **Las skills de un proyecto**, en el propio repositorio del proyecto, en
  `.opencode/skills/`. Viajan con el código, quien clone el repo las recibe,
  y nacen cuando el proyecto las necesita. Es lo que hace la serie
  «Programar sin escribir código» con Sereno: cada skill aparece en su
  episodio, con su etiqueta.

Lo que no hay que hacer es montar tu `~/.config/opencode` real del host:
entrarían tu historial, tus claves y tus cosas personales, y la habitación
dejaría de estar cerrada. Y tampoco cocinar skills en la imagen pública:
es para cualquiera, y cada cambio de skill obligaría a reconstruirla.

## La habitación cerrada: puertas, no encierro

El diseño no es «sin red», es **puertas firmadas y nada más**:

- **Modelos**: tu gateway o llama-swap, en tu red.
- **Notas**: tu ZenNotes (o lo que uses), en tu red.
- **Leer internet**: a través de tu buscador (RustXNG/SearXNG), no directo.
- **git**: solo contra los repositorios que autorices.
- **Dependencias**: solo las despensas oficiales, `index.crates.io`,
  `static.crates.io` y `registry.npmjs.org`. Nada de precargar cachés
  gigantes en la imagen: se baja de la despensa cuando hace falta.

Cómo se implementa, sin magia:

1. El contenedor del agente vive en una **red interna de Podman**
   (`Internal=true`): no tiene salida directa a internet.
2. Un **proxy tinyproxy** es el único con una pata fuera. Solo deja pasar
   HTTPS (CONNECT al puerto 443) hacia los dominios de una lista blanca
   (`proxy/filter.txt`); todo lo demás, denegado.
3. Los servicios de tu casa (llama-swap, ZenNotes, RustXNG) se unen a la
   misma red interna y el agente los alcanza por nombre, sin proxy.
4. El agente recibe `HTTPS_PROXY` apuntando al proxy, así cargo, pnpm,
   npm y git descargan solo por la puerta.

En `examples/quadlet/` tienes las tres piezas listas para copiar a
`~/.config/containers/systemd/`:

```bash
# 1. Construye el proxy en local y prepara tu lista blanca
podman build -t localhost/opencode-egress-proxy -f proxy/Containerfile proxy/
mkdir -p ~/.config/opencode-rootless
cp proxy/filter.txt ~/.config/opencode-rootless/filter.txt
#    edita filter.txt: descomenta/adapta gateway, ZenNotes, RustXNG, git

# 2. Copia los Quadlets y arranca
cp examples/quadlet/* ~/.config/containers/systemd/
systemctl --user daemon-reload
systemctl --user start opencode-proxy opencode

# 3. Autoactualización de la imagen (opcional, recomendado)
systemctl --user enable --now podman-auto-update.timer
```

El Quadlet de ejemplo arranca OpenCode en modo servidor
(`opencode serve`, puerto 4096 solo en localhost). Para la TUI sobre ese
mismo contenedor: `podman exec -it opencode opencode`.

### Limitaciones honestas de las puertas

- El proxy filtra por **nombre de dominio** en el CONNECT. No inspecciona
  el tráfico cifrado: si un dominio permitido sirve contenido malo, pasa.
  La defensa sigue siendo lockfiles, versiones fijadas y revisar el diff.
- Solo pasa **HTTPS por el 443**. git por SSH no atraviesa el proxy: usa
  remotos HTTPS para los repos autorizados, o une tu Gitea a la red
  interna y llega por nombre.
- Las herramientas que ignoren `HTTPS_PROXY` simplemente no tendrán red.
  Eso es una característica, no un fallo, pero puede sorprender.
- La lista blanca es tuya: si añades un dominio, has firmado otra puerta.
  El proxy no puede distinguir «descargar un crate» de «exfiltrar datos a
  ese mismo dominio».

## Fijar la versión (grabaciones, episodios, reproducibilidad)

`latest` se mueve cada vez que OpenCode publica y la imagen pasa las
pruebas. Si necesitas que el entorno no cambie —por ejemplo, grabar una
serie de episodios y que la audiencia use exactamente lo mismo—, fija la
etiqueta de versión y quita la autoactualización:

```ini
Image=ghcr.io/atareao/opencode-rootless:2.6.6
# sin AutoUpdate=registry
```

Cada etiqueta `X.Y.Z` es la imagen con esa versión exacta de OpenCode
dentro. Nadie está obligado a usar este contenedor para seguir nada: es
una habitación ofrecida, no un requisito.

## Seguridad y límites

- **Rootless y usuario sin privilegios** dentro (uid 1000), capacidades
  retiradas (`DropCapability=all`) y `NoNewPrivileges`.
- **Sin socket de Podman/Docker** montado. Si se lo das, la habitación
  deja de serlo.
- Lo montado sí puede romperse: el agente puede destrozar tu carpeta de
  trabajo. Git con commits frecuentes sigue siendo el cinturón.
- Las claves de modelos que metas en la configuración del contenedor son
  alcanzables por el agente. Usa claves con límite de gasto.
- La imagen se construye en GitHub Actions desde este repo; las acciones
  están fijadas por SHA y los permisos del workflow son mínimos.

## Construir en local

```bash
podman build -t opencode-rootless -f Containerfile .
podman run --rm --entrypoint opencode opencode-rootless --version
```

## Licencia

MIT. Ver [LICENSE](LICENSE).
