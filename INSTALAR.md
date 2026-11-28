# Cómo instalar «Series en español» en tu iPhone (sin computadora)

Esta app es nativa: se instala como una app de verdad (no es un acceso directo de Safari). Escucha el episodio por el micrófono, reconoce la voz y traduce **dentro del iPhone**, y muestra los subtítulos en una **ventanita flotante encima de DramaBox**. **No graba ni comparte la pantalla.**

Como no está en el App Store, se instala gratis con **SideStore**, que firma la app con tu Apple ID. La primera vez lleva unos 20 minutos. Necesitás Wi-Fi.

## Antes de empezar: un Apple ID aparte

Para mayor seguridad, creá un **Apple ID nuevo** que uses solo para esto, desde Safari en https://account.apple.com («Crear tu cuenta de Apple»). No hace falta cerrar la sesión de tu cuenta principal en el iPhone: el Apple ID nuevo solo se escribe dentro de SideStore. Así tu cuenta principal, con tus fotos y pagos, no se toca. No tenés que pagar nada.

## Paso 1. Instalar LocalDevVPN (App Store, gratis)

1. Abrí este link en el iPhone: https://apps.apple.com/app/localdevvpn/id6755608044
2. Instalala, abrila y aceptá cuando pida agregar la VPN. No manda tus datos afuera: solo hace que el iPhone se hable a sí mismo para poder instalar apps.

## Paso 2. Instalar SideStore con SideInstaller (solo iOS 27)

> Usá **solo** la página oficial **sideinstaller.net**. La página **sideinstaller.com es falsa**.

1. En Safari abrí https://sideinstaller.net/ y seguí sus instrucciones para instalar SideInstaller (te va a pedir instalar un perfil: Ajustes > General > VPN y gestión de dispositivos > instalar).
2. Activá el **Modo de desarrollador**: Ajustes > Privacidad y seguridad > Modo de desarrollador > activar (el iPhone se reinicia y te pregunta si lo confirmás: tocá Activar).
3. Volvé a Ajustes > Privacidad y seguridad > Modo de desarrollador y tocá **«Vincular con SideInstaller»** (Pair with SideInstaller).
4. Abrí SideInstaller, conectá **LocalDevVPN**, e instalá **SideStore**. Cuando pida Apple ID, poné el **Apple ID nuevo**.
5. Abrí SideStore y entrá con el mismo Apple ID nuevo.
   - Si aparece el error **-80045**, esperá unos minutos y probá de nuevo; si sigue, en SideStore > Settings cambiá el servidor de Anisette por otro de la lista.

## Paso 3. Borrar SideInstaller (ya no hace falta)

1. Mantené apretado el ícono de **SideInstaller** > Eliminar app.
2. Ajustes > General > VPN y gestión de dispositivos: borrá el **perfil DNS / de SideInstaller** si quedó instalado.
   Quedan solo SideStore y LocalDevVPN, que sí se usan.

## Paso 4. Instalar «Series en español»

Con LocalDevVPN conectada, abrí en Safari del iPhone uno de estos links:

- **Instalar directo:** `sidestore://install?url=https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/SeriesEnEspanol.ipa`
- **O agregar la fuente** (así SideStore te avisa cuando haya versión nueva): `sidestore://source?url=https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/apps.json`

**La forma más segura:** abrí SideStore, andá a **Sources**, tocá **+** y pegá esta dirección:
`https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/apps.json`
Después buscá «Series en español» en esa fuente y tocá **Get / Free**.

**Otra forma:** descargá el archivo en Safari desde https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/SeriesEnEspanol.ipa (se guarda en Archivos > Descargas) y en SideStore andá a **My Apps**, tocá **+** y elegí `SeriesEnEspanol.ipa`.

## Paso 5. Primera vez dentro de la app

1. Abrí **Series en español**.
2. Elegí **Chino** o **Inglés** y tocá **«Preparar chino y español»** (con Wi-Fi). Aceptá la descarga del iPhone. Después funciona sin internet.
3. Tocá **Empezar** y aceptá el permiso del **micrófono** (y el de reconocimiento de voz).
4. Tocá **Probar**: el iPhone dice una frase y tienen que aparecer los subtítulos en español.

## Cómo se usa con DramaBox

1. En Series en español tocá **Empezar**. Se abre la **ventanita flotante** con los subtítulos.
2. Abrí **DramaBox** y poné el episodio **con el parlante del iPhone, sin auriculares**, con el volumen a más de la mitad.
3. La ventanita queda encima de DramaBox. Podés moverla, agrandarla con dos dedos o esconderla al costado.
4. **⏸** en la ventanita pausa los subtítulos, **▶** los sigue.
5. Para terminar, volvé a la app y tocá **Detener**.

## Cada 7 días: renovar

Con un Apple ID gratis, Apple hace que las apps instaladas así venzan a los 7 días. Para que no venza: **abrí SideStore, conectá LocalDevVPN (con Wi-Fi) y tocá «Refresh All»** una vez por semana. Si se venció, hacé lo mismo y vuelve a abrir.

## Si algo no anda

| Problema | Qué hacer |
|---|---|
| No aparecen subtítulos | Revisá que DramaBox suene por el parlante (sin auriculares ni Bluetooth) y que la barrita de nivel se mueva. |
| Sale el texto en chino y no en español | Tocá «Preparar chino y español» con Wi-Fi y aceptá la descarga. |
| No se abre la ventanita flotante | Ajustes > General > Imagen en imagen > activar «Iniciar automáticamente». |
| «Sin permiso del micrófono» | Ajustes > Apps > Series en español > activar Micrófono. |
| La app no abre (vencida) | Abrí SideStore con LocalDevVPN y tocá Refresh All. |
