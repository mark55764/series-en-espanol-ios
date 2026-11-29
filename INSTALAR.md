# Cómo instalar «Series en español» en tu iPhone

Esta app es nativa: se instala como una app de verdad (no es un acceso directo de Safari). Escucha el episodio por el micrófono, reconoce la voz y traduce **dentro del iPhone**, y muestra los subtítulos en una **ventanita flotante encima de DramaBox**. **No graba ni comparte la pantalla.**

Como no está en el App Store, se instala gratis con **SideStore**, que firma la app con tu Apple ID. La primera vez lleva unos 20 a 30 minutos. Necesitás Wi-Fi.

SideStore se puede instalar de dos formas. La **opción A** usa una computadora y un cable **una sola vez**: es el método oficial y el más confiable. La **opción B** se hace solo desde el iPhone con SideInstaller, pero depende de un certificado de otra empresa que Apple puede anular en cualquier momento.

## Antes de empezar: un Apple ID aparte

Para mayor seguridad, creá un **Apple ID nuevo** que uses solo para esto, desde Safari en https://account.apple.com («Crear tu cuenta de Apple»). No hace falta cerrar la sesión de tu cuenta principal en el iPhone: el Apple ID nuevo solo se escribe dentro de SideStore. Así tu cuenta principal, con tus fotos y pagos, no se toca. No tenés que pagar nada.

## Paso 1. Instalar LocalDevVPN (App Store, gratis)

1. Abrí este link en el iPhone: https://apps.apple.com/app/localdevvpn/id6755608044
2. Instalala, abrila y aceptá cuando pida agregar la VPN. No manda tus datos afuera: solo hace que el iPhone se hable a sí mismo para poder instalar apps.

## Paso 2. Activar el Modo de desarrollador

Ajustes > Privacidad y seguridad > **Modo de desarrollador** > activar. El iPhone se reinicia y pregunta si lo confirmás: tocá **Activar** y poné tu código.

## Paso 3, opción A (recomendada). Instalar SideStore con una computadora y cable

Sirve una computadora con Windows 10/11 de 64 bits, Mac o Linux, donde se puedan instalar programas, y un cable que pase datos (algunos cables solo cargan). Si abrís la app de Manus en esa computadora, Manus puede bajar e instalar los programas y guiarte.

1. **Windows:** instalar **iTunes** (mejor el de la página de Apple; si no anda, el de Microsoft Store o la app «Dispositivos Apple»). En Mac no hace falta nada. En Linux hace falta `usbmuxd`.
2. Instalar **iloader** solo desde https://iloader.app/ o https://github.com/nab138/iloader (es gratis; cualquier sitio que lo cobre es falso).
3. Conectar el iPhone por cable, desbloquearlo, tocar **Confiar** y poner tu código.
4. En el iPhone, conectar **LocalDevVPN**.
5. En iloader, iniciar sesión con el **Apple ID nuevo** (la contraseña y el código de verificación escribilos vos) e instalar **SideStore**.
6. Abrir SideStore en el iPhone y entrar con el mismo Apple ID nuevo. Si dice «Desarrollador no confiable»: Ajustes > General > VPN y gestión de dispositivos > tu Apple ID > **Confiar**.
7. Si la computadora no es tuya, no guardes la contraseña en iloader y desinstalalo al terminar. Después la computadora no hace falta más: la renovación semanal se hace desde el iPhone.

## Paso 3, opción B. Instalar SideStore solo desde el iPhone con SideInstaller (iOS 27)

> Usá **solo** la página oficial **sideinstaller.net**. La página **sideinstaller.com es falsa**.

La instalación desde el App Store («Open Minis») fue retirada; hoy queda el método «Legacy» de https://sideinstaller.net/install.html. Hay un video en español en https://sideinstaller.net/help.html.

1. En Safari abrí https://sideinstaller.net/install.html y aceptá los términos.
2. Tocá **Install DNS profile**, instalalo en Ajustes y después elegí **SideInstaller** en Ajustes > General > VPN y gestión de dispositivos > DNS.
3. Tocá **Install** en un certificado válido (hoy solo figura válido «Ecolab Inc»; si no abre, probá otro).
4. Ajustes > General > VPN y gestión de dispositivos: tocá el certificado y **Confiar**.
5. Abrí SideInstaller con **LocalDevVPN** conectada, elegí **SideStore**, poné el **Apple ID nuevo** y tocá instalar. SideInstaller muestra un **código de 6 dígitos**: escribilo en el aviso que aparece en Ajustes.
6. Abrí SideStore y entrá con el mismo Apple ID nuevo.

Con las dos opciones: si aparece el error **-80045** al entrar en SideStore, esperá unos minutos y probá de nuevo; si sigue, en SideStore > Settings cambiá el servidor de Anisette por otro de la lista.

## Paso 4. Solo si usaste la opción B: borrar SideInstaller

1. Mantené apretado el ícono de **SideInstaller** > Eliminar app.
2. Ajustes > General > VPN y gestión de dispositivos: borrá el **perfil DNS de SideInstaller** y el certificado de la empresa si quedaron.
   Quedan solo SideStore y LocalDevVPN, que sí se usan.

## Paso 5. Instalar «Series en español»

Con LocalDevVPN conectada, abrí en Safari del iPhone uno de estos links:

- **Instalar directo:** `sidestore://install?url=https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/SeriesEnEspanol.ipa`
- **O agregar la fuente** (así SideStore te avisa cuando haya versión nueva): `sidestore://source?url=https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/apps.json`

**La forma más segura:** abrí SideStore, andá a **Sources**, tocá **+** y pegá esta dirección:
`https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/apps.json`
Después buscá «Series en español» en esa fuente y tocá **Get / Free**.

**Otra forma:** descargá el archivo en Safari desde https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/SeriesEnEspanol.ipa (se guarda en Archivos > Descargas) y en SideStore andá a **My Apps**, tocá **+** y elegí `SeriesEnEspanol.ipa`.

## Paso 6. Primera vez dentro de la app

1. Abrí **Series en español**.
2. Elegí **Chino** o **Inglés** y tocá **Preparar** para ese idioma y español (con Wi-Fi). Aceptá la descarga del iPhone. Después funciona sin internet.
3. Tocá **Empezar** y aceptá el permiso del **micrófono** (y el de reconocimiento de voz).
4. Activá **Doblaje en español** y tocá **Probar**. El iPhone dice una frase en el idioma elegido. Comprobá que aparezca el subtítulo y que después se escuche esa frase en español.

## Cómo se usa con DramaBox

1. En Series en español tocá **Empezar**. Se abre la **ventanita flotante** con los subtítulos.
2. Abrí **DramaBox** y poné el episodio **con el parlante del iPhone, sin auriculares**, con el volumen a más de la mitad.
3. La ventanita queda encima de DramaBox. Podés moverla, agrandarla con dos dedos o esconderla al costado.
4. Con **Doblaje en español** activo, escuchás la traducción después de cada frase reconocida. El audio original sigue sonando. Mientras habla la voz española, el micrófono puede perder parte de la siguiente frase. Para seguir sólo con subtítulos, apagá el doblaje.
5. **⏸** en la ventanita pausa la escucha y el doblaje. Tocá **▶** para seguir.
6. Para terminar, volvé a la app y tocá **Detener**.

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
