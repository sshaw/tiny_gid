# frozen_string_literal: true

require "uri"

class TinyGID
  VERSION = "0.1.3"
  FORMAT = "gid://%s/%s/%s"
  REGEX = %r{\Agid://([^/]+)/([^/]+)/([^/?]+)(?:\?(.*?))?\z}

  module MethodMissing  # :nodoc:
    def method_missing(name, *arguments, &block)
      # TODO: need to ensure we're not calling ourselves

      id = arguments.shift
      raise ArgumentError, "gid::#{name} requires an ID" unless id

      # gid::Foo!(id) accepts a scalar ID or a global ID. A global ID is returned as-is.
      if name.end_with?("!")
        return id if id.is_a?(String) && id =~ REGEX
        name = name.to_s.chomp("!")
      end

      params = (arguments[0] || {}).dup
      raise TypeError, "gid::#{name} params must be a Hash. Received: #{params.class}" unless params.is_a?(Hash)

      app = params.delete(:__app__) || TinyGID.app
      raise "gid::#{name} cannot be generated: missing app name" unless app

      gid = sprintf(FORMAT, app, name, URI.encode_www_form_component(id))
      return gid unless params.any?

      gid << "?" << URI.encode_www_form(params)
    end
  end

  include MethodMissing         # 🤸‍♀️
  extend MethodMissing          # 🤸‍♂️

  class << self
    # In GlobalID app names must be valid URI hostnames: alphanumeric and hyphen characters only
    def app=(name)
      @app = name
    end

    def app(name = nil)
      if block_given?
        raise ArgumentError, "block provided without an app name to scope to" unless name

        begin
          Thread.current[:__tiny_gid_app__] = name
          yield self
        ensure
          Thread.current[:__tiny_gid_app__] = nil
        end

        return
      end

      # No block but given a name, just set it :|
      @app = name if name

      case
      when Thread.current[:__tiny_gid_app__]
        Thread.current[:__tiny_gid_app__]
      when @app
        @app
      when defined?(Rails) && Rails.respond_to?(:application) && Rails.application.respond_to?(:name)
        Rails.application.name
      end
    end

    def parse(gid)
      raise ArgumentError, "'#{gid}' is not a valid global id" unless gid =~ REGEX

      parsed = [$1, $2, $3]
      parsed << Hash[URI.decode_www_form($4)] if $4 && !$4.empty?
      parsed
    end

    def to_sc(gid)
      parse(gid)[2]
    end
  end

  def initialize(app)
    raise ArgumentError, "app required" if app.to_s.strip.empty?
    @app = app
  end

  def parse(gid)
    parsed = TinyGID.parse(gid)
    raise ArgumentError, "gid contains the wrong app: '#{parsed[0]}' must be '#@app'" unless parsed[0] == @app

    parsed
  end

  def to_sc(gid)
    TinyGID.to_sc(gid)
  end

  def method_missing(name, *arguments, &block)
    id = arguments.shift

    options = arguments.shift || {}
    options = options.merge(:__app__ => @app) unless options.include?(:app)

    super(name, id, options, &block)
  end
end
