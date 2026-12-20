# frozen_string_literal: true

require "spec_helper"
require "thor"
require "fileutils"
require "json"

RSpec.describe "TrelloToolThor" do
  around do |example|
    @target_dir = ensure_tmp_dir
    FileUtils.cp_r(fixture_path("root_dir_partial/."), @target_dir)
    Dir.chdir(@target_dir) do
      load File.expand_path("../lib/trello_tool_thor.rb", __dir__)
      example.run
    end
  end

  subject { TrelloToolThor.new }

  describe "#extract_id_from_url" do
    it "works" do
      expect(subject.send(:extract_id_from_url, "https://trello.com/b/dqz4FA0K/fnc-focus")).to eq("dqz4FA0K")
    end
    it "raises" do
      expect do
        subject.send(:extract_id_from_url, "https://wherever.com/any-old-rubbish")
      end.to raise_error(/any-old-rubbish/)
    end
  end

  describe "#card" do
    let(:client) { instance_double(TrelloTool::TrelloClient) }
    let(:checklists) do
      [instance_double(Trello::Checklist, name: "Steps",
                                          check_items: [{ "name" => "step one", "state" => "complete" },
                                                        { "name" => "step two", "state" => "incomplete" }])]
    end
    let(:attachments) do
      [instance_double(Trello::Attachment, url: "https://example.com/doc.pdf")]
    end
    let(:card) do
      instance_double(Trello::Card, name: "A card", desc: "Some description",
                                    url: "https://trello.com/c/aBcD1234/1-a-card",
                                    checklists: checklists, attachments: attachments,
                                    list: instance_double(Trello::List, name: "TO DO"),
                                    members: [instance_double(Trello::Member, username: "timdiggins", full_name: "Tim Diggins")],
                                    labels: [instance_double(Trello::Label, name: "bug")],
                                    due: Time.utc(2027, 1, 12, 12), due_complete: false)
    end
    let(:comments) { [{ author: "timdiggins", date: "2026-10-07T10:00:00.000Z", text: "Claude writes: done" }] }

    before do
      allow(subject).to receive(:client).and_return(client)
      allow(client).to receive(:find_card).with("aBcD1234").and_return(card)
      allow(client).to receive(:card_comments).with(card).and_return(comments)
    end

    def output_of_card(card_id)
      output = StringIO.new
      $stdout = output
      subject.card(card_id)
      output.string
    ensure
      $stdout = STDOUT
    end

    it "outputs json with title, description and url" do
      expect(JSON.parse(output_of_card("aBcD1234"))).to include(
        "title" => "A card",
        "description" => "Some description",
        "url" => "https://trello.com/c/aBcD1234/1-a-card"
      )
    end

    it "outputs checklists with item completion state" do
      expect(JSON.parse(output_of_card("aBcD1234"))["checklists"]).to eq(
        [{ "name" => "Steps",
           "items" => [{ "name" => "step one", "complete" => true },
                       { "name" => "step two", "complete" => false }] }]
      )
    end

    it "outputs attachment urls" do
      expect(JSON.parse(output_of_card("aBcD1234"))["attachment_urls"]).to eq(["https://example.com/doc.pdf"])
    end

    it "outputs the list, members, labels and comments" do
      expect(JSON.parse(output_of_card("aBcD1234"))).to include(
        "list" => "TO DO",
        "members" => ["timdiggins (Tim Diggins)"],
        "labels" => ["bug"],
        "comments" => [{ "author" => "timdiggins", "date" => "2026-10-07T10:00:00.000Z", "text" => "Claude writes: done" }]
      )
    end

    it "outputs the due date, and whether it is marked complete" do
      expect(JSON.parse(output_of_card("aBcD1234"))).to include("due" => "2027-01-12T12:00:00Z", "due_complete" => false)
    end

    it "outputs a null due date for a card without one" do
      allow(card).to receive(:due).and_return(nil)
      expect(JSON.parse(output_of_card("aBcD1234"))).to include("due" => nil)
    end

    it "accepts a card url instead of an id" do
      expect(JSON.parse(output_of_card("https://trello.com/c/aBcD1234/1-a-card"))).to include("title" => "A card")
    end
  end

  describe "card commands" do
    let(:client) { instance_double(TrelloTool::TrelloClient) }
    let(:triage) { instance_double(Trello::List, id: "l1", name: "Triage", board_id: "b1") }
    let(:todo) { instance_double(Trello::List, id: "l2", name: "TO DO", board_id: "b1") }
    let(:bug) { instance_double(Trello::Label, id: "lab1", name: "bug") }
    let(:board) do
      instance_double(Trello::Board, id: "b1", name: "Main board", lists: [triage, todo], labels: [bug])
    end
    let(:card_url) { "https://trello.com/c/aBcD1234/1-a-card" }
    let(:steps) do
      instance_double(Trello::Checklist, id: "cl1", name: "Steps",
                                         check_items: [{ "id" => "i1", "name" => "write the specs", "state" => "incomplete" },
                                                       { "id" => "i2", "name" => "write the code", "state" => "incomplete" }])
    end
    let(:card) do
      instance_double(Trello::Card, id: "c1", name: "A card", desc: "", url: card_url, checklists: [steps], attachments: [],
                                    board_id: "b1", list_id: "l1", list: triage, member_ids: [], members: [], labels: [],
                                    due: nil, due_complete: false)
    end
    let(:tim) { instance_double(Trello::Member, id: "m1", username: "timdiggins", full_name: "Tim Diggins") }
    let(:dom) { instance_double(Trello::Member, id: "m2", username: "dominicf", full_name: "Dominic Freeman") }
    let(:found) do
      [{ "name" => "Fix the snitch", "url" => "https://trello.com/c/one", "idList" => "l2", "labels" => [{ "name" => "bug" }],
         "due" => "2027-01-12T12:00:00.000Z" },
       { "name" => "Tidy up", "url" => "https://trello.com/c/two", "idList" => "l1", "labels" => [{ "name" => "" }] },
       { "name" => "In an archived list", "url" => "https://trello.com/c/three", "idList" => "gone", "labels" => [] }]
    end

    before do
      allow(client).to receive(:find_board).and_return(board)
      allow(client).to receive(:find_card).with("aBcD1234").and_return(card)
      allow(client).to receive(:card_comments).and_return([])
    end

    def thor(options = {})
      TrelloToolThor.new([], options).tap { |instance| allow(instance).to receive(:client).and_return(client) }
    end

    describe "#search" do
      before { allow(client).to receive(:search_cards).with(board, "snitch").and_return(found) }

      it "prints the cards as markdown grouped by list, in board order, without cards of archived lists" do
        expect { thor.search("snitch") }.to output(
          "\n# Triage (1 cards)\n\n* [Tidy up](https://trello.com/c/two)\n" \
          "\n# TO DO (1 cards)\n\n* [Fix the snitch](https://trello.com/c/one) [bug] (due 2027-01-12)\n\n"
        ).to_stdout
      end

      it "prints json with --json" do
        expected = [
          { "title" => "Tidy up", "url" => "https://trello.com/c/two", "board" => "Main board", "list" => "Triage", "labels" => [],
            "due" => nil },
          { "title" => "Fix the snitch", "url" => "https://trello.com/c/one", "board" => "Main board", "list" => "TO DO",
            "labels" => ["bug"], "due" => "2027-01-12T12:00:00.000Z" }
        ]
        expect { thor(json: true).search("snitch") }.to output(satisfy { |json| JSON.parse(json) == expected }).to_stdout
      end

      it "says when nothing matches" do
        allow(client).to receive(:search_cards).and_return([])
        expect { thor.search("snitch") }.to output("no cards found\n").to_stdout
      end
    end

    describe "#cards" do
      it "prints every open card of the board" do
        expect(client).to receive(:open_cards).with(board).and_return(found)
        expect { thor.cards }.to output(/# Triage \(1 cards\).*Tidy up.*# TO DO \(1 cards\).*Fix the snitch/m).to_stdout
      end
    end

    describe "listing across the configured boards" do
      let(:main_url) { "https://trello.com/b/ybm8h8MC/robottesting" }
      let(:backlog_url) { "https://trello.com/b/bAcKlOg1/backlog" }
      let(:archive_url) { "https://trello.com/b/aRcHiVe1/archive-2025" }
      let(:backlog) do
        instance_double(Trello::Board, id: "b2", name: "Backlog", lists: [instance_double(Trello::List, id: "l9", name: "Someday")])
      end
      let(:archive) do
        instance_double(Trello::Board, id: "b3", name: "Archive 2025", lists: [instance_double(Trello::List, id: "l8", name: "v1.2.3")])
      end
      let(:in_backlog) { [{ "name" => "Later", "url" => "https://trello.com/c/four", "idList" => "l9", "labels" => [] }] }
      let(:in_archive) { [{ "name" => "Shipped", "url" => "https://trello.com/c/five", "idList" => "l8", "labels" => [] }] }

      before do
        configuration = TrelloToolThor.configuration
        allow(configuration).to receive_messages(main_board_url: main_url, backlog_board_urls: [backlog_url],
                                                 archive_board_url: archive_url, archive_board_urls: [archive_url])
        allow(client).to receive(:find_board).with(main_url).and_return(board)
        allow(client).to receive(:find_board).with(backlog_url).and_return(backlog)
        allow(client).to receive(:find_board).with(archive_url).and_return(archive)
        allow(client).to receive(:search_cards).with(board, "snitch").and_return(found)
        allow(client).to receive(:search_cards).with(backlog, "snitch").and_return(in_backlog)
      end

      it "searches the main and backlog boards, grouping by board and then by list" do
        expect { thor.search("snitch") }.to output(
          "\n# Main board\n\n## Triage (1 cards)\n\n* [Tidy up](https://trello.com/c/two)\n" \
          "\n## TO DO (1 cards)\n\n* [Fix the snitch](https://trello.com/c/one) [bug] (due 2027-01-12)\n" \
          "\n# Backlog\n\n## Someday (1 cards)\n\n* [Later](https://trello.com/c/four)\n\n"
        ).to_stdout
      end

      it "leaves out a board with nothing to show, and names the board in the json" do
        allow(client).to receive(:search_cards).with(board, "snitch").and_return([])
        expect { thor.search("snitch") }.to output("\n# Backlog\n\n## Someday (1 cards)\n\n* [Later](https://trello.com/c/four)\n\n").to_stdout
        expected = [{ "title" => "Later", "url" => "https://trello.com/c/four", "board" => "Backlog", "list" => "Someday",
                      "labels" => [], "due" => nil }]
        expect { thor(json: true).search("snitch") }.to output(satisfy { |json| JSON.parse(json) == expected }).to_stdout
      end

      it "searches only the main board with --only-main, printing it as one board" do
        expect(client).not_to receive(:search_cards).with(backlog, anything)
        expect { thor(only_main: true).search("snitch") }.to output(/\A\n# Triage \(1 cards\).*# TO DO \(1 cards\)/m).to_stdout
      end

      it "searches the archive boards as well with --include-archive-boards" do
        expect(client).to receive(:search_cards).with(archive, "snitch").and_return(in_archive)
        expect { thor(include_archive_boards: true).search("snitch") }
          .to output(/# Main board.*# Backlog.*# Archive 2025\n\n## v1.2.3 \(1 cards\)\n\n\* \[Shipped\]/m).to_stdout
      end

      it "searches one board alone when given its url" do
        expect(client).not_to receive(:search_cards).with(board, anything)
        expect { thor.search("snitch", backlog_url) }.to output("\n# Someday (1 cards)\n\n* [Later](https://trello.com/c/four)\n\n").to_stdout
      end

      it "refuses a board url with one of the flags, and both flags, searching nothing" do
        expect(client).not_to receive(:search_cards)
        expect { thor(only_main: true).search("snitch", backlog_url) }.to raise_error(Thor::Error, /BOARD_URL/)
        expect { thor(only_main: true, include_archive_boards: true).search("snitch") }.to raise_error(Thor::Error, /not both/)
      end

      it "lists every card of the main and backlog boards" do
        expect(client).to receive(:open_cards).with(board).and_return(found)
        expect(client).to receive(:open_cards).with(backlog).and_return(in_backlog)
        expect { thor.cards }.to output(/# Main board.*Tidy up.*Fix the snitch.*# Backlog\n\n## Someday.*Later/m).to_stdout
      end

      it "prints the configured boards by role, marking the one lists are archived to" do
        allow(TrelloToolThor.configuration).to receive(:archive_board_urls)
          .and_return([archive_url, "https://trello.com/b/aRcHiVe0/archive-2024"])
        expect { thor.boards }.to output(
          "\n# main (1 boards)\n\n* #{main_url}\n" \
          "\n# backlog (1 boards)\n\n* #{backlog_url}\n" \
          "\n# archive (2 boards)\n\n* #{archive_url} (lists are archived to this one)\n" \
          "* https://trello.com/b/aRcHiVe0/archive-2024\n\n"
        ).to_stdout
      end
    end

    describe "#comment" do
      it "adds the comment to the card" do
        expect(card).to receive(:add_comment).with("see the plan")
        expect { thor.comment(card_url, "see the plan") }.to output("commented on #{card_url}\n").to_stdout
      end

      it "reads the comment from --file" do
        path = File.join(@target_dir, "comment.md")
        File.write(path, "# Findings\n\nlong text")
        expect(card).to receive(:add_comment).with("# Findings\n\nlong text")
        expect { thor(file: path).comment("aBcD1234") }.to output(/commented/).to_stdout
      end

      it "refuses an empty comment, and text plus --file" do
        expect(card).not_to receive(:add_comment)
        expect { thor.comment(card_url, "  ") }.to raise_error(Thor::Error, /empty/)
        expect { thor(file: "x.md").comment(card_url, "text") }.to raise_error(Thor::Error, /not both/)
      end
    end

    describe "#create" do
      let(:created) { { "id" => "aBcD1234", "url" => card_url } }

      before { allow(client).to receive(:search_cards).and_return([]) }

      it "creates the card in the named list and prints it" do
        expect(client).to receive(:create_card).with(todo, title: "A card", description: "why", top: false, label_ids: [])
                                               .and_return(created)
        expect { thor(title: " A card ", desc: "why").create("TO DO") }
          .to output(/\Acreated #{Regexp.escape(card_url)} in "TO DO"\n\{.*"title": "A card"/m).to_stdout
      end

      it "defaults the list to default_list_name_for_new_cards, and takes the description, labels and position" do
        allow(TrelloToolThor.configuration).to receive(:default_list_name_for_new_cards).and_return("Triage")
        path = File.join(@target_dir, "card.md")
        File.write(path, "# Why\n\nbecause")
        expect(client).to receive(:create_card).with(triage, title: "A card", description: "# Why\n\nbecause", top: true,
                                                             label_ids: ["lab1"]).and_return(created)
        expect { thor(title: "A card", desc_file: path, label: ["Bug"], top: true).create }.to output(/in "Triage"/).to_stdout
      end

      it "sets a due date with --due, and refuses one that isn't a date, creating nothing" do
        expect(client).to receive(:create_card).with(todo, hash_including(title: "A card", due: "2027-01-12T12:00:00.000Z"))
                                               .and_return(created)
        expect { thor(title: "A card", due: "2027-01-12").create("TO DO") }.to output(/created/).to_stdout
        expect { thor(title: "A card", due: "next week").create("TO DO") }.to raise_error(Thor::Error, /YYYY-MM-DD/)
      end

      it "needs a list when none is configured" do
        expect { thor(title: "A card").create }.to raise_error(Thor::Error, /default_list_name_for_new_cards/)
      end

      it "names the board's lists and labels when one isn't found, creating nothing" do
        expect(client).not_to receive(:create_card)
        expect { thor(title: "A card").create("Nowhere") }.to raise_error(Thor::Error, /no list called "Nowhere".*Triage, TO DO/)
        expect { thor(title: "A card", label: ["nope"]).create("TO DO") }.to raise_error(Thor::Error, /no label called "nope".*bug/)
      end

      it "finds a list that differs only by case" do
        expect(client).to receive(:create_card).with(todo, hash_including(title: "A card")).and_return(created)
        expect { thor(title: "A card").create("to do") }.to output(/in "TO DO"/).to_stdout
      end

      it "stops when a card with that title exists, unless --force" do
        expect(client).to receive(:search_cards).with(board, '"A card"')
                                                .and_return([{ "name" => "a card ", "url" => "https://trello.com/c/dup" }])
        expect(client).not_to receive(:create_card)
        expect { thor(title: "A card").create("TO DO") }.to raise_error(Thor::Error, %r{already exists: https://trello.com/c/dup.*--force})
      end

      it "creates a duplicate with --force without searching" do
        expect(client).not_to receive(:search_cards)
        expect(client).to receive(:create_card).and_return(created)
        expect { thor(title: "A card", force: true).create("TO DO") }.to output(/created/).to_stdout
      end

      it "refuses an empty title, and both --desc and --desc-file" do
        expect { thor(title: " ").create("TO DO") }.to raise_error(Thor::Error, /--title is empty/)
        expect { thor(title: "A card", desc: "x", desc_file: "y.md").create("TO DO") }.to raise_error(Thor::Error, /not both/)
      end
    end

    describe "#checklist" do
      it "adds only the items that aren't there yet, and prints the checklist" do
        expect(steps).to receive(:add_item).with("release", false, "bottom")
        expect { thor(items: ["write the code", "release", "release"]).checklist(card_url, "Steps") }
          .to output(satisfy { |json| JSON.parse(json)["name"] == "Steps" }).to_stdout
      end

      it "creates the checklist when the card has none of that name, ticking the items with --checked" do
        deploy = instance_double(Trello::Checklist, name: "Deploy", check_items: [])
        expect(card).to receive(:create_new_checklist).with("Deploy") do
          allow(card).to receive(:checklists).and_return([steps, deploy])
        end
        expect(deploy).to receive(:add_item).with("migrate", true, "bottom")
        expect { thor(items: ["migrate"], checked: true).checklist(card_url, "Deploy") }.to output(/"name": "Deploy"/).to_stdout
      end
    end

    describe "#check" do
      it "ticks the item with that text" do
        expect(client).to receive(:set_check_item_state).with(card, hash_including("id" => "i2"), complete: true)
        expect { thor.check(card_url, "Write the code") }.to output(%(ticked "write the code" on #{card_url}\n)).to_stdout
      end

      it "finds an item by a part only it has, and unticks with --uncheck" do
        expect(client).to receive(:set_check_item_state).with(card, hash_including("id" => "i1"), complete: false)
        expect { thor(uncheck: true).check(card_url, "specs") }.to output(/unticked "write the specs"/).to_stdout
      end

      it "names the items when none or several match, changing nothing" do
        expect(client).not_to receive(:set_check_item_state)
        expect { thor.check(card_url, "deploy") }
          .to raise_error(Thor::Error, /no item matching "deploy".*"write the specs", "write the code"/)
        expect { thor.check(card_url, "write") }.to raise_error(Thor::Error, /more than one item matching "write"/)
      end

      it "looks only in the named checklist" do
        expect { thor(checklist: "Deploy").check(card_url, "specs") }.to raise_error(Thor::Error, /no checklist called "Deploy"/)
      end
    end

    describe "#move" do
      it "moves the card to the bottom of the list" do
        expect(client).to receive(:move_card).with(card, position: "bottom", list: todo)
        expect { thor.move(card_url, "TO DO") }.to output(%(moved #{card_url} to the bottom of "TO DO"\n)).to_stdout
      end

      it "moves it to the top with --top" do
        expect(client).to receive(:move_card).with(card, position: "top", list: todo)
        expect { thor(top: true).move(card_url, "TO DO") }.to output(/to the top of "TO DO"/).to_stdout
      end

      it "repositions within the card's own list when no list is named" do
        expect(client).to receive(:move_card).with(card, position: "top", list: nil)
        expect { thor(top: true).move(card_url) }.to output(/to the top of its list/).to_stdout
      end

      it "leaves a card that is already in the named list alone" do
        expect(client).not_to receive(:move_card)
        expect { thor.move(card_url, "Triage") }.to output(%(already in "Triage": #{card_url}\n)).to_stdout
      end

      it "needs a list or a position, not both positions, and a list that exists" do
        expect(client).not_to receive(:move_card)
        expect { thor.move(card_url) }.to raise_error(Thor::Error, /LIST_NAME, --top or --bottom/)
        expect { thor(top: true, bottom: true).move(card_url, "TO DO") }.to raise_error(Thor::Error, /not both/)
        expect { thor.move(card_url, "Nowhere") }.to raise_error(Thor::Error, /no list called "Nowhere"/)
      end

      context "with a card on another board" do
        let(:elsewhere_url) { "https://trello.com/c/eF567890/9-elsewhere" }
        let(:elsewhere) { instance_double(Trello::Card, id: "c9", url: elsewhere_url, board_id: "b9", list_id: "l9") }

        before do
          allow(client).to receive(:find_card).with("eF567890").and_return(elsewhere)
        end

        it "refuses to move it across boards unless the list's board is named explicitly" do
          expect(client).not_to receive(:move_card)
          expect { thor.move(elsewhere_url, "TO DO") }
            .to raise_error(Thor::Error, /"TO DO" is on a different board than the card.*BOARD_URL/)
        end

        it "moves it across boards when the list's board is named" do
          expect(client).to receive(:move_card).with(elsewhere, position: "bottom", list: todo)
          expect { thor.move(elsewhere_url, "TO DO", "https://trello.com/b/b1/main") }
            .to output(/moved #{elsewhere_url} to the bottom of "TO DO"/).to_stdout
        end
      end
    end

    describe "#due" do
      it "sets the due date (noon UTC of that day) and says there was none before" do
        expect(client).to receive(:set_due).with(card, due: "2027-01-12T12:00:00.000Z")
        expect { thor.due(card_url, "2027-01-12") }.to output("due 2027-01-12 (had no due date): #{card_url}\n").to_stdout
      end

      it "prints the date it replaced" do
        allow(card).to receive(:due).and_return(Time.utc(2026, 12, 12, 12))
        expect(client).to receive(:set_due).with(card, due: "2027-01-12T12:00:00.000Z")
        expect { thor.due(card_url, "2027-01-12") }.to output("due 2027-01-12 (was 2026-12-12): #{card_url}\n").to_stdout
      end

      it "removes the due date with --clear" do
        allow(card).to receive(:due).and_return(Time.utc(2026, 12, 12, 12))
        expect(client).to receive(:set_due).with(card, due: nil)
        expect { thor(clear: true).due(card_url) }.to output("cleared the due date (was 2026-12-12): #{card_url}\n").to_stdout
      end

      it "needs a date or --clear, not both, and a date that is one, changing nothing" do
        expect(client).not_to receive(:set_due)
        expect { thor.due(card_url) }.to raise_error(Thor::Error, /DATE \(YYYY-MM-DD\) or --clear/)
        expect { thor(clear: true).due(card_url, "2027-01-12") }.to raise_error(Thor::Error, /not both/)
        expect { thor.due(card_url, "12/01/2027") }.to raise_error(Thor::Error, /YYYY-MM-DD/)
        expect { thor.due(card_url, "2027-02-30") }.to raise_error(Thor::Error, /YYYY-MM-DD/)
      end
    end

    describe "#add_member" do
      before do
        allow(client).to receive(:me).and_return(tim)
        allow(client).to receive(:board_members).with(card).and_return([tim, dom])
      end

      it "adds me by default" do
        expect(card).to receive(:add_member).with(tim)
        expect { thor.add_member(card_url) }.to output("added timdiggins (Tim Diggins) to #{card_url}\n").to_stdout
      end

      it "finds a board member by username, full name, or a part of the full name only they have" do
        expect(card).to receive(:add_member).with(dom).exactly(3).times
        expect { thor.add_member(card_url, "DominicF") }.to output(/added dominicf/).to_stdout
        expect { thor.add_member(card_url, "dominic freeman") }.to output(/added dominicf/).to_stdout
        expect { thor.add_member(card_url, "Freeman") }.to output(/added dominicf/).to_stdout
      end

      it "removes with --remove" do
        allow(card).to receive(:member_ids).and_return(%w[m1 m2])
        expect(card).to receive(:remove_member).with(dom)
        expect { thor(remove: true).add_member(card_url, "dominicf") }
          .to output("removed dominicf (Dominic Freeman) from #{card_url}\n").to_stdout
      end

      it "changes nothing when the member is already on the card, or isn't there to remove" do
        expect(card).not_to receive(:add_member)
        expect(card).not_to receive(:remove_member)
        allow(card).to receive(:member_ids).and_return(["m1"])
        expect { thor.add_member(card_url) }.to output(/already a member: timdiggins/).to_stdout
        expect { thor(remove: true).add_member(card_url, "dominicf") }.to output(/not a member: dominicf/).to_stdout
      end

      it "names the board's members when none or several match, changing nothing" do
        expect(card).not_to receive(:add_member)
        expect { thor.add_member(card_url, "nobody") }
          .to raise_error(Thor::Error, /no member matching "nobody".*timdiggins \(Tim Diggins\), dominicf/)
        expect { thor.add_member(card_url, "i") }.to raise_error(Thor::Error, /more than one member matching "i"/)
      end
    end

    describe "#label" do
      let(:claude) { instance_double(Trello::Label, id: "lab2", name: "✨ Claude") }

      before do
        allow(board).to receive(:labels).and_return([bug, claude])
        allow(client).to receive(:board_of).with(card).and_return(board)
      end

      it "adds the named labels, case-insensitively" do
        expect(card).to receive(:add_label).with(bug)
        expect(card).to receive(:add_label).with(claude)
        expect { thor.label(card_url, "Bug", "✨ claude") }.to output("labelled #{card_url} with bug, ✨ Claude\n").to_stdout
      end

      it "reports a label already on the card instead of adding it again" do
        allow(card).to receive(:labels).and_return([bug])
        expect(card).to receive(:add_label).with(claude)
        expect(card).not_to receive(:add_label).with(bug)
        expect { thor.label(card_url, "bug", "✨ Claude") }
          .to output("labelled #{card_url} with ✨ Claude\nalready labelled bug: #{card_url}\n").to_stdout
      end

      it "takes the named labels off with --remove" do
        allow(card).to receive(:labels).and_return([bug, claude])
        expect(card).to receive(:remove_label).with(bug)
        expect(card).to receive(:remove_label).with(claude)
        expect { thor(remove: true).label(card_url, "Bug", "✨ claude") }
          .to output("removed bug, ✨ Claude from #{card_url}\n").to_stdout
      end

      it "reports a label that isn't on the card instead of removing it, and adds nothing" do
        allow(card).to receive(:labels).and_return([bug])
        expect(card).to receive(:remove_label).with(bug)
        expect(card).not_to receive(:remove_label).with(claude)
        expect(card).not_to receive(:add_label)
        expect { thor(remove: true).label(card_url, "bug", "✨ Claude") }
          .to output("removed bug from #{card_url}\nnot labelled ✨ Claude: #{card_url}\n").to_stdout
      end

      it "names the board's labels for an unknown one with --remove, changing nothing" do
        expect(card).not_to receive(:remove_label)
        expect { thor(remove: true).label(card_url, "nope") }.to raise_error(Thor::Error, /no label called "nope".*bug, ✨ Claude/)
      end

      it "needs a name, and names the board's labels for an unknown one, changing nothing" do
        expect(card).not_to receive(:add_label)
        expect { thor.label(card_url) }.to raise_error(Thor::Error, /at least one label/)
        expect { thor.label(card_url, "nope") }.to raise_error(Thor::Error, /no label called "nope".*bug, ✨ Claude/)
      end
    end

    describe "#describe" do
      let(:claude) { instance_double(Trello::Label, id: "lab2", name: "✨ Claude") }
      let(:old_description) { "# Why\n\nsee plans/2026-10-09_old and plans/2026-10-10_other\n" }

      before { allow(card).to receive(:desc).and_return(old_description) }

      def description_file(text)
        File.join(@target_dir, "card.md").tap { |path| File.write(path, text) }
      end

      it "replaces the description from --file, printing the one it replaced" do
        expect(client).to receive(:set_description).with(card, description: "# Why\n\nnew")
        expect { thor(file: description_file("# Why\n\nnew")).describe(card_url) }
          .to output("replaced the description of #{card_url}. It was:\n#{old_description}").to_stdout
      end

      it "says so when the card had no description" do
        allow(card).to receive(:desc).and_return("")
        expect(client).to receive(:set_description).with(card, description: "new")
        expect { thor(file: description_file("new")).describe(card_url) }
          .to output("set the description of #{card_url} (it had none)\n").to_stdout
      end

      it "changes one part with --replace OLD NEW, taking NEW literally" do
        expect(client).to receive(:set_description)
          .with(card, description: "# Why\n\nsee plans/archived/\\0 and plans/2026-10-10_other\n")
        expect { thor(replace: ["plans/2026-10-09_old", "plans/archived/\\0"]).describe(card_url) }
          .to output(/\Areplaced the description of #{Regexp.escape(card_url)}\. It was:\n# Why/).to_stdout
      end

      it "refuses --replace unless OLD is there exactly once, changing nothing" do
        expect(client).not_to receive(:set_description)
        expect { thor(replace: %w[nowhere x]).describe(card_url) }.to raise_error(Thor::Error, /"nowhere" is not in the description/)
        expect { thor(replace: ["plans/", "x"]).describe(card_url) }
          .to raise_error(Thor::Error, %r{"plans/" is in the description 2 times})
        expect { thor(replace: ["only-one"]).describe(card_url) }.to raise_error(Thor::Error, /--replace OLD NEW/)
        expect { thor(replace: ["", "x"]).describe(card_url) }.to raise_error(Thor::Error, /--replace OLD NEW/)
      end

      it "needs --file or --replace, not both, and a description that isn't empty or too long" do
        expect(client).not_to receive(:set_description)
        expect { thor.describe(card_url) }.to raise_error(Thor::Error, /--file PATH or --replace OLD NEW/)
        expect { thor(file: "x.md", replace: %w[a b]).describe(card_url) }.to raise_error(Thor::Error, /not both/)
        expect { thor(file: description_file(" \n")).describe(card_url) }.to raise_error(Thor::Error, /description is empty/)
        expect { thor(file: description_file("x" * 16_385)).describe(card_url) }.to raise_error(Thor::Error, /16384/)
      end

      it "refuses a card without the --require-label label, naming the labels it has" do
        allow(card).to receive(:labels).and_return([bug])
        expect(client).not_to receive(:set_description)
        expect { thor(file: description_file("new"), require_label: "✨ Claude").describe(card_url) }
          .to raise_error(Thor::Error, /isn't labelled "✨ Claude" \(its labels: bug\)/)
        expect { thor(file: description_file("new"), require_label: " ").describe(card_url) }
          .to raise_error(Thor::Error, /--require-label is empty/)
      end

      it "goes ahead on a card that has the --require-label label, whatever its case" do
        allow(card).to receive(:labels).and_return([bug, claude])
        expect(client).to receive(:set_description).with(card, description: "new")
        expect { thor(file: description_file("new"), require_label: "✨ claude").describe(card_url) }.to output(/replaced/).to_stdout
      end
    end

    describe "#rename" do
      it "changes the card's title, printing the one it had" do
        expect(client).to receive(:rename_card).with(card, title: "A better card")
        expect { thor.rename(card_url, " A better card ") }.to output(%(renamed "A card" to "A better card": #{card_url}\n)).to_stdout
      end

      it "refuses an empty title, and a card without the --require-label label, changing nothing" do
        expect(client).not_to receive(:rename_card)
        expect { thor.rename(card_url, " ") }.to raise_error(Thor::Error, /new title is empty/)
        expect { thor(require_label: "✨ Claude").rename(card_url, "x") }
          .to raise_error(Thor::Error, /isn't labelled "✨ Claude" \(its labels: none\)/)
      end

      it "goes ahead on a card that has the --require-label label" do
        allow(card).to receive(:labels).and_return([bug])
        expect(client).to receive(:rename_card).with(card, title: "x")
        expect { thor(require_label: "Bug").rename(card_url, "x") }.to output(/renamed/).to_stdout
      end
    end

    describe "#attach" do
      let(:pr_url) { "https://github.com/org/repo/pull/1" }

      it "attaches a link" do
        expect(card).to receive(:add_attachment).with(pr_url, "")
        expect { thor.attach(card_url, pr_url) }.to output("attached #{pr_url} to #{card_url}\n").to_stdout
      end

      it "reports a link that is already attached instead of adding it again" do
        allow(card).to receive(:attachments).and_return([instance_double(Trello::Attachment, url: pr_url)])
        expect(card).not_to receive(:add_attachment)
        expect { thor.attach(card_url, pr_url) }.to output("already attached: #{pr_url} on #{card_url}\n").to_stdout
      end

      it "uploads a file, with --name, and prints the attachment's url" do
        path = File.join(@target_dir, "shot.png")
        File.write(path, "png")
        response = instance_double(Trello::Response, body: '{"url":"https://trello.com/1/cards/c1/attachments/a1/download/shot.png"}')
        expect(card).to receive(:add_attachment).with(an_instance_of(File), "the screenshot").and_return(response)
        expect { thor(name: "the screenshot").attach(card_url, path) }
          .to output(%r{attached shot.png to #{card_url}: https://trello.com/1/cards/c1/attachments/a1/download/shot.png}).to_stdout
      end
    end

    describe "#rename_item" do
      it "renames the item with that text" do
        expect(client).to receive(:rename_check_item).with(card, hash_including("id" => "i2"), name: "write the app")
        expect { thor.rename_item(card_url, "the code", "write the app") }
          .to output(%(renamed "write the code" to "write the app" on #{card_url}\n)).to_stdout
      end

      it "refuses an empty new text, and an ambiguous item, changing nothing" do
        expect(client).not_to receive(:rename_check_item)
        expect { thor.rename_item(card_url, "specs", " ") }.to raise_error(Thor::Error, /new text is empty/)
        expect { thor.rename_item(card_url, "write", "x") }.to raise_error(Thor::Error, /more than one item matching/)
      end
    end

    describe "#rename_checklist" do
      it "renames the checklist of that name" do
        expect(client).to receive(:rename_checklist).with(steps, name: "2026-10-09_plan")
        expect { thor.rename_checklist(card_url, "Steps", "2026-10-09_plan") }
          .to output(%(renamed checklist "Steps" to "2026-10-09_plan" on #{card_url}\n)).to_stdout
      end

      it "refuses an empty new name, and names the checklists when there is none of that name" do
        expect(client).not_to receive(:rename_checklist)
        expect { thor.rename_checklist(card_url, "Steps", " ") }.to raise_error(Thor::Error, /new name is empty/)
        expect { thor.rename_checklist(card_url, "Deploy", "x") }.to raise_error(Thor::Error, /no checklist called "Deploy".*"Steps"/)
      end
    end

    describe "#remove_item" do
      it "deletes the item with that text" do
        expect(client).to receive(:remove_check_item).with(card, hash_including("id" => "i1"))
        expect { thor.remove_item(card_url, "specs") }.to output(%(removed "write the specs" from #{card_url}\n)).to_stdout
      end

      it "looks only in the named checklist, changing nothing when it isn't there" do
        expect(client).not_to receive(:remove_check_item)
        expect { thor(checklist: "Deploy").remove_item(card_url, "specs") }.to raise_error(Thor::Error, /no checklist called "Deploy"/)
      end
    end
  end

  describe "#config" do
    let(:config_filepath) { File.join(@target_dir, TrelloTool::DefaultConfiguration::FILE_NAME) }
    context "with no config file" do
      before do
        File.unlink(config_filepath)
      end
      it "outputs file" do
        expect { subject.config }.to change { File.exist?(config_filepath) }.from(be_falsey)
      end
      it "mentions" do
        expect { subject.config }.to output(/Generated/).to_stdout
      end
    end
    context "with config file" do
      before do
        FileUtils.copy_file(fixture_path("root_dir_bad", "trello_tool.yml"), config_filepath)
      end
      it "doesn't output file" do
        expect { subject.config }.not_to change { TrelloTool::Configuration.new(@target_dir).to_h }
      end

      it "doesn't mention" do
        expect { subject.config }.not_to output(/Generated/).to_stdout
      end
      it "mentions fields needing configuration" do
        expect { subject.config }.not_to output(/main_board_url.*archive_board_url/).to_stdout
      end
    end
  end
end
