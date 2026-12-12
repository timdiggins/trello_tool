# frozen_string_literal: true

require "psych"

module TrelloTool
  # wraps configuration of key features of Trello Tool and automatically pulls in
  # from a yml file in a specific location and can generate on demand
  module DefaultConfiguration
    FILE_NAME = "trello_tool.yml"
    DEFAULTS = {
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
    }.freeze
  end
  Configuration = Struct.new(*DefaultConfiguration::DEFAULTS.keys, keyword_init: true) do
    include DefaultConfiguration

    def initialize(root_dir = Dir.pwd)
      @root_dir = root_dir
      super(DefaultConfiguration::DEFAULTS)
      load_from_config_file if config_file_exists?
    end

    # generates a file based on current settings
    def generate
      File.open(config_file, "w") do |f|
        Psych.dump(to_h { |k, v| [k.to_s, v] }, f)
      end
    end

    def config_file_exists?
      File.exist?(config_file)
    end

    def config_file
      File.join(config_dir, DefaultConfiguration::FILE_NAME)
    end

    # an ordered array of expected list names before the version and month names
    def expected_list_names
      @expected_list_names ||= initial_list_names + [todo_list_name,
                                                     doing_list_name] + done_list_names + [next_version_list_name]
    end

    # @return [String, nil] the board lists are archived to: the archive_board_url key, or without it the first of
    #   the archive_board_urls key
    def archive_board_url
      self[:archive_board_url] || Array(self[:archive_board_urls]).first
    end

    # @return [Array<String>] every archive board, starting with the one lists are archived to
    def archive_board_urls
      ([self[:archive_board_url]] + Array(self[:archive_board_urls])).compact.uniq
    end

    # @return [Hash{String => Array<String>}] the configured board urls under "main", "backlog" and "archive"
    def board_urls_by_role
      { "main" => [main_board_url].compact, "backlog" => Array(backlog_board_urls), "archive" => archive_board_urls }
    end

    # @return [Array<String>] the urls of the boards a listing covers: the main board and the backlog boards, or
    #   only the main board, or the archive boards as well
    def listing_board_urls(only_main: false, include_archive: false)
      roles = ["main"]
      roles << "backlog" unless only_main
      roles << "archive" if include_archive
      board_urls_by_role.values_at(*roles).flatten.uniq
    end

    def divider_list_name?(list_name)
      divider_list_matcher.match?(list_name)
    end

    def divider_list_matcher
      @divider_list_matcher ||= begin
        pieces = divider_template.split(/(%s)/)
        pieces = pieces.map { |piece| piece == "%s" ? ".+" : Regexp.escape(piece) }
        Regexp.new("\\A#{pieces.join}\\Z")
      end
    end

    def version_list_name?(list_name)
      version_list_matcher.match?(list_name)
    end

    def version_list_matcher
      @version_list_matcher ||= Regexp.new("\\A#{format(version_template, '\d+[.]\d+[.]\d+')}")
    end

    def month_template=(template)
      self.divider_template = template
      puts "DEPRECATED: use divider_template instead of month_template"
    end

    protected

    def config_dir
      @config_dir ||= find_config_dir
    end

    def find_config_dir
      [
        File.join(@root_dir, "config"),
        @root_dir
      ].each do |target|
        return target if Dir.exist?(target)
      end
    end

    def load_from_config_file
      Psych.safe_load(File.read(config_file)).each do |key, value|
        if respond_to?("#{key}=")
          send("#{key}=", value)
        else
          # a file written for a newer version must not stop every command
          warn "trello_tool: ignoring unknown key #{key.inspect} in #{config_file}"
        end
      end
      self.initial_list_names ||= []
      self.backlog_board_urls ||= []
      self[:archive_board_urls] ||= []
    end
  end
end
