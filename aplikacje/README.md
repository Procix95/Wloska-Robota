# Aplikacje Włoska Robota (Android)

- `klient/` – aplikacja dla klientów (menu i alergeny, godziny i zamknięte dni, konto z kartą QR i kodami, dowóz i kontakt, TESTOWE zamawianie).
- `admin/` – aplikacja dla administracji i obsługi (skaner QR, Dziś, zamówienia, godziny i zamknięte dni, ceny i komunikat, pełny panel ze strony).
- Obie używają tej samej bazy Firebase co strona `wloskarobota.eu`.
- APK buduje GitHub Actions (`.github/workflows/aplikacje.yml`). Po scaleniu do `main` pliki trafiają do wydania **aplikacje-najnowsze**.
- Podpis: `debug.keystore` (stały klucz, żeby kolejne wersje aktualizowały się na telefonie). To nie jest klucz do Google Play.

