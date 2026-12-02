# ai-skills

Osobista biblioteka skilli inżynierskich do użycia w różnych projektach. Codex jest pierwszym sprawdzanym narzędziem. Każdy własny skill ma standardowy format [Agent Skills](https://agentskills.io/specification).

## Instalacja na Macu

Sklonuj lub zaktualizuj to repozytorium i uruchom w jego katalogu:

```bash
python3 scripts/install.py
```

Wymagania: Git, Python 3.9 lub nowszy oraz dostęp do sieci przy pierwszym pobraniu zewnętrznych skilli. Polecenie tworzy dowiązania w `~/.agents/skills`, skąd Codex widzi skille we wszystkich lokalnych projektach. Trzymaj klon w stałym miejscu. Jeśli go przeniesiesz, przenieś też jego stare dowiązania poza `~/.agents/skills` i ponownie uruchom instalator. Do próby bez zmiany globalnej konfiguracji użyj `--destination` ze ścieżką do pustego katalogu.

Instalator zostawia istniejące kopie o identycznej zawartości. Jeśli kopia o tej samej nazwie różni się treścią, polecenie poda jej ścieżkę. Zachowaj ją poza `~/.agents/skills` i uruchom instalację ponownie, jeśli chcesz przejść na wersję z biblioteki.

## Własne i zewnętrzne skille

- **Własny skill:** utwórz `skills/nazwa-skilla/SKILL.md` z polami YAML `name` i `description`. `name` powinno odpowiadać nazwie katalogu. Dodaj do tego samego katalogu potrzebne przykłady, skrypty i materiały. Uruchom instalator po dodaniu skilla. Zmiany w już podłączonym katalogu są widoczne przez dowiązanie.
- **Zewnętrzny skill:** dodaj adres repozytorium HTTPS, pełny SHA commitu i ścieżkę katalogu skilla do `skills.lock.json`. Zacznij od sprawdzenia instrukcji, skryptów i licencji u autora. Aktualizację rób przez zmianę SHA po przejrzeniu zmian. Instalator pobierze przypiętą wersję i przełączy dowiązania, którymi zarządza. Pobrane kopie są przechowywane lokalnie w `.cache/`.
- **Zmiana firmy:** trzymaj tutaj własne, przenośne materiały oraz odnośniki do zewnętrznych źródeł. Wiedza zależna od firmy, jej kod, dane i poświadczenia mają swoje miejsce w jej środowisku.

Pierwszy zestaw obejmuje `grill-with-docs`, `grilling` i `domain-modeling` z [mattpocock/skills](https://github.com/mattpocock/skills). Jeśli w Codexie polecenie `$grill-with-docs` zgłasza brak narzędzia `Skill`, dołącz `$grilling` i `$domain-modeling` bezpośrednio w tej samej wiadomości.
