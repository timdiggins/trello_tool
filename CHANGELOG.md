## [Unreleased]

* dropped support for Ruby below 3.4.
* added `due` (sets a card's due date, or with `--clear` removes it) and `create --due`
* `card` also prints the card's due date and whether it is marked complete; `search` and `cards` show a due date
  (`due` in the `--json` rows)

## [0.7.0] - 2026-10-15

* added `rename_checklist`

## [0.6.0] - 2026-10-14

* `card` also prints the card's list, members, labels and comments
* `move` into the list the card is already in changes nothing
* added `label` (adds labels to an existing card), `attach` (a link, or a file upload),
  `rename_item` and `remove_item` (a checklist item)

## [0.5.0] - 2026-10-07

* added `add_member` (a board member by username or full name, or "me" by default; `--remove` to reverse)

## [0.4.0] - 2026-10-02

* added `search` and `cards` (find cards in a board; markdown or `--json`)
* added `comment`, `create`, `checklist`, `check` and `move` (change cards), and the
  `default_list_name_for_new_cards` configuration key for `create`
* commands that fail now exit non-zero

## [0.3.0] - 2026-09-04

* added `summarize_as_md_long`

## [0.2.0] - 2022-05-21

* added `summarize_as_md_long`

## [0.1.0] - 2022-05-21

- Initial release
