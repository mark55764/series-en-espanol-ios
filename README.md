# Series en español (iPhone)

App nativa para iPhone con **subtítulos y doblaje opcional en español** para episodios de **DramaBox** en chino o en inglés.

Escucha el diálogo por el micrófono, lo reconoce con el reconocimiento de voz de Apple (`SpeechAnalyzer`) y lo traduce con el traductor de Apple (`Translation`), todo **dentro del iPhone**. Los subtítulos aparecen en una ventanita flotante (Imagen en imagen) encima de DramaBox. **No graba ni comparte la pantalla** y el audio no sale del teléfono.

Al traducir una frase terminada, la app puede usar como contexto la frase anterior del episodio. Si no puede separar ambas con confianza, vuelve a traducir la frase actual por sí sola.

**Doblaje en español** usa la voz del iPhone para leer las traducciones terminadas sobre el audio original. Mientras habla, la app deja de reconocer el sonido del parlante para evitar traducir su propia voz. Puede perder diálogo que se superponga o saltar una lectura atrasada para seguir el ritmo de la escena.

- Requiere iOS 26 o más nuevo (pensada para iOS 27).
- Se instala con SideStore: ver **[INSTALAR.md](INSTALAR.md)**. En `docs/` hay una página con botones lista para GitHub Pages (Settings › Pages › rama `main`, carpeta `/docs`).
- Descarga directa del IPA: https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/SeriesEnEspanol.ipa
- Fuente para SideStore: https://github.com/mark55764/series-en-espanol-ios/releases/latest/download/apps.json

## Cómo se compila

Cada cambio en `main` se compila en GitHub Actions (`macos-26`, Xcode 26) con XcodeGen, sin firmar (`CODE_SIGNING_ALLOWED=NO`); SideStore la firma en el iPhone. El flujo publica una versión nueva con `SeriesEnEspanol.ipa` y `apps.json`.

| Archivo | Qué hace |
|---|---|
| `Sources/Escucha.swift` | Micrófono y reconocimiento de voz en el iPhone. |
| `Sources/Traductor.swift` | Traducción al español en el iPhone. |
| `Sources/AppModel.swift` | Ordena los subtítulos (uno por vez, sin mezclar frases), ajustes e historial. |
| `Sources/Ventanita.swift` | Ventanita flotante con los subtítulos encima de DramaBox. |
| `Sources/PantallaPrincipal.swift`, `Sources/Tema.swift` | Pantalla y estilo. |
