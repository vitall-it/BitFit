# BitFit van VitAll IT

Bijwerken, opruimen en versnellen van Windows-pc's, in één venster.

![Zo ziet BitFit eruit](schermafbeelding.png)

## Installeren

1. Open **Terminal** (Windows-toets, typ *Terminal*, Enter).
2. Plak deze regel en druk op Enter:

```
[Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/vitall-it/BitFit/main/installeren.ps1 | iex
```

BitFit staat daarna op het bureaublad en in het Startmenu, en werkt zichzelf automatisch bij.

## Veiligheid

BitFit gebruikt alleen wat al op de pc staat (Windows, winget, Microsoft Store, Windows Update) en installeert geen extra software.
Nieuwe versies van BitFit worden alleen geplaatst als de digitale handtekening van VitAll IT klopt.

Huidige versie: 0.72 (16-12-2026)
