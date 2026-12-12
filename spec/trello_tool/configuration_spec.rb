# frozen_string_literal: true

require "fileutils"
require File.expand_path("../../lib/trello_tool/configuration.rb", __dir__)

RSpec.describe TrelloTool::Configuration do
  around do |example|
    default_configuration_location = File.join(File.expand_path("../..", __dir__), TrelloTool::DefaultConfiguration::FILE_NAME)
    moved_location = nil
    if File.exist?(default_configuration_location)
      moved_location = File.join(File.expand_path("../../tmp", __dir__), TrelloTool::DefaultConfiguration::FILE_NAME)
      puts "moving from #{default_configuration_location} to #{moved_location}"
      FileUtils.mv(default_configuration_location, moved_location)
    else
      puts "doesn't exist: #{default_configuration_location}"
    end
    example.run
    FileUtils.mv(moved_location, default_configuration_location) if moved_location
  end

  let(:defaults) do
    {
      main_board_url: nil,
      archive_board_url: nil,
      next_version_list_name: "next version",
      todo_list_name: "TO DO",
      doing_list_name: "-- DOING --",
      initial_list_names: %w[Triage Reference],
      done_list_names: ["Done"],
      version_template: "v%s",
      divider_template: "[%s]",
      too_many_doing: 2,
      too_many_todo: 10,
      default_list_name_for_new_cards: nil,
      backlog_board_urls: [],
      archive_board_urls: []
    }
  end
  let(:configured) do
    {
      main_board_url: "somewhere-over-the-rainbow",
      archive_board_url: "unconfigured",
      next_version_list_name: "Prochaine version",
      todo_list_name: "A faire",
      doing_list_name: "En cours",
      initial_list_names: [],
      done_list_names: ["Accomplis"],
      version_template: "v-%s",
      divider_template: "[ %s ]",
      too_many_doing: 10,
      too_many_todo: 14
    }
  end

  it "can generate an empty configuration" do
    config = TrelloTool::Configuration.new
    defaults.each do |k, v|
      expect(config.send(k)).to eq(v), "#{k}: expected #{v.inspect}, but got #{config.send(k)}"
    end
    expect(config.to_h).to include(**defaults)
    expect(config.to_h.keys).to contain_exactly(*defaults.keys)
  end

  it "can read from a config folder when it exists" do
    config = TrelloTool::Configuration.new(fixture_path("config_dir_bad"))
    expect(config.to_h).to include(configured)
  end
  it "can read from a root folder" do
    config = TrelloTool::Configuration.new(fixture_path("root_dir_bad"))
    expect(config.to_h).to include(configured)
  end
  it "can read a partial and it should be filled in with defaults" do
    full = TrelloTool::Configuration.new(fixture_path("root_dir_good"))
    partial = TrelloTool::Configuration.new(fixture_path("root_dir_partial"))
    expect(full.to_h.keys).to contain_exactly(*partial.to_h.keys)
    expect(full.to_h.sort).to eq(partial.to_h.sort)
  end

  describe "boards" do
    let(:main) { "https://trello.com/b/ybm8h8MC/robottesting" }
    let(:archive_target) { "https://trello.com/b/oSBZkoUn/robottesting2" }
    let(:backlogs) { ["https://trello.com/b/bAcKlOg1/backlog", "https://trello.com/b/bAcKlOg2/backlog-to-sort"] }
    let(:older_archive) { "https://trello.com/b/aRcHiVe1/archive-2025" }

    # the fixture has a key this version doesn't know, which is reported on stderr
    def boards_configuration
      config = nil
      expect { config = TrelloTool::Configuration.new(fixture_path("root_dir_boards")) }
        .to output(/ignoring unknown key "a_key_from_a_newer_version" in .*trello_tool.yml/).to_stderr
      config
    end

    it "reads the backlog and archive boards, ignoring a key it doesn't know" do
      config = boards_configuration
      expect(config.backlog_board_urls).to eq(backlogs)
      expect(config.archive_board_urls).to eq([archive_target, older_archive])
      expect(config.main_board_url).to eq(main)
    end

    it "lists the boards by role, the archive target first among the archive boards and only once" do
      expect(boards_configuration.board_urls_by_role)
        .to eq("main" => [main], "backlog" => backlogs, "archive" => [archive_target, older_archive])
    end

    it "gives the boards a listing covers: main and backlog, only main, or with the archive boards" do
      config = boards_configuration
      expect(config.listing_board_urls).to eq([main, *backlogs])
      expect(config.listing_board_urls(only_main: true)).to eq([main])
      expect(config.listing_board_urls(include_archive: true)).to eq([main, *backlogs, archive_target, older_archive])
    end

    it "archives to the first of archive_board_urls when there is no archive_board_url" do
      config = TrelloTool::Configuration.new(fixture_path("root_dir_good"))
      config.archive_board_url = nil
      config.archive_board_urls = [older_archive, archive_target]
      expect(config.archive_board_url).to eq(older_archive)
      expect(config.archive_board_urls).to eq([older_archive, archive_target])
      expect(config.to_h).to include(archive_board_url: nil)
    end

    it "puts archive_board_url first among the archive boards, once, when both are given" do
      config = TrelloTool::Configuration.new(fixture_path("root_dir_good"))
      config.archive_board_urls = [older_archive, archive_target]
      expect(config.archive_board_url).to eq(archive_target)
      expect(config.archive_board_urls).to eq([archive_target, older_archive])
      expect(config.to_h).to include(archive_board_urls: [older_archive, archive_target])
    end

    it "has no archive board when neither is given" do
      config = TrelloTool::Configuration.new(ensure_tmp_dir)
      expect(config.archive_board_url).to be_nil
      expect(config.archive_board_urls).to eq([])
    end

    it "has just the main board to list, and the archive target, when no others are configured" do
      config = TrelloTool::Configuration.new(fixture_path("root_dir_good"))
      expect(config.listing_board_urls).to eq([main])
      expect(config.board_urls_by_role).to eq("main" => [main], "backlog" => [], "archive" => [archive_target])
    end
  end

  it "can output to a standard folder" do
    dir = ensure_tmp_dir
    config = TrelloTool::Configuration.new(dir)
    expect { config.generate }.to change {
      File.exist?(File.join(dir, "trello_tool.yml"))
    }.from(be_falsey).to(be_truthy)
  end

  describe "#month_template= (deprecated)" do
    subject { TrelloTool::Configuration.new }
    it "treats as divider_template" do
      expect { subject.month_template = "-- %s --" }.to change { subject.divider_template }.to "-- %s --"
    end
    it "outputs deprecated" do
      expect do
        subject.month_template = "-- %s --"
      end.to output(/deprecated/i).to_stdout
    end
  end

  describe "#version_list_matcher" do
    subject { TrelloTool::Configuration.new }
    it "works" do
      expect(subject.version_list_matcher.match?("v1.2.3")).to be_truthy
      expect(subject.version_list_matcher.match?("flong")).to be_falsey
    end
  end

  describe "#divider_list_matcher" do
    subject { TrelloTool::Configuration.new }
    it "works" do
      expect(subject.divider_list_matcher.match?("[ Flong ]")).to be_truthy
      expect(subject.divider_list_matcher.match?("[v1.2.3]")).to be_truthy
      expect(subject.divider_list_matcher.match?("v1.2.3")).to be_falsey
      expect(subject.divider_list_matcher.match?("flong")).to be_falsey
    end
  end
end
