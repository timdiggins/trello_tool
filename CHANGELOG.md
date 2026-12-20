## [0.8.1] - 2026-12-20

* `move` to a list on another board works when its BOARD_URL is given: the request now names the
  destination board, where Trello used to refuse the list as not on the card's board. Without a
  BOARD_URL a cross-board move is refused (the bare form means the main board's list, which used
  to fail at Trello and would otherwise now move the card off its board by surprise)

## [0.8.0] - 2026-12-12

* dropped support for Ruby below 3.4.
* added `due` (sets a card's due date, or with `--clear` removes it) and `create --due`
* `card` also prints the card's due date and whether it is marked complete; `search` and `cards` show a due date
  (`due` in the `--json` rows)
* added the `backlog_board_urls` and `archive_board_urls` configuration keys, and `boards` (prints the configured
  boards by role)
* `archive_board_url` is optional: without it lists are archived to the first of `archive_board_urls`
* `search` and `cards` without a BOARD_URL cover the main board and the backlog boards, grouped by board
  (`board` in the `--json` rows); `--only-main` keeps to the main board, `--include-archive-boards` adds the
  archive boards
* a key in `trello_tool.yml` that this version doesn't know is reported and ignored, where it used to stop every
  command
* added `label --remove` (takes labels off a card)
* added `describe` (replaces a card's description from a file, or one part of it with `--replace OLD NEW`) and
  `rename` (changes a card's title); both print what they replaced, and with `--require-label NAME` refuse a card
  that doesn't have that label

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
