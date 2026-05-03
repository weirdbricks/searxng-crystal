require "http/server"
require "json"
require "uri"

class SearchServer
  @scheduler : RoundRobinScheduler
  @cache : CacheStore
  @engines : Hash(String, Engine)
  @config : ServerConfig

  def initialize(config : ServerConfig, cache : CacheStore, engines : Array(Engine))
    @config = config
    @cache = cache
    @engines = Hash(String, Engine).new

    engines.each do |engine|
      @engines[engine.name] = engine
    end

    @scheduler = RoundRobinScheduler.new(engines.map(&.name))
  end

  def start : Nil
    server = HTTP::Server.new do |context|
      handle_request(context)
    end

    address = server.bind_tcp(@config.host, @config.port)
    Log.info { "SearXNG-Crystal listening on http://#{@config.host}:#{@config.port}" }
    server.listen
  end

  private def handle_request(context : HTTP::Server::Context) : Nil
    path = context.request.path
    query_params = context.request.query_params

    path_parts = path.split('?')
    path = path_parts[0]

    case path
    when "/search"
      handle_search(context, query_params)
    when "/"
      context.response.content_type = "text/html"
      context.response.print("<html><body><h1>SearXNG-Crystal</h1><p>Use /search?q=query&format=json</p></body></html>")
    else
      context.response.status_code = 404
      context.response.print("Not found")
    end
  end

  private def handle_search(context : HTTP::Server::Context, params : HTTP::Params) : Nil
    query = params["q"]? || ""
    format = params["format"]? || "json"
    count = (params["count"]? || "5").to_i

    if query.empty?
      context.response.status_code = 400
      context.response.print("Missing query parameter: q")
      return
    end

    count = Math.min(Math.max(count, 1), 10)

    lang = params["language"]? || "en"
    safesearch = (params["safesearch"]? || "1").to_i

    cache_key = CacheStore.make_key(query, lang, safesearch)

    json_result = @cache.fetch(cache_key) do
      results = perform_search(query, count)
      SearchResponse.new(results, query).to_json
    end

    response = SearchResponse.from_json(json_result)

    context.response.content_type = "application/json"
    context.response.print(response.to_json)
  end

  private def perform_search(query : String, count : Int32) : Array(SearchResult)
    engine_name = @scheduler.next_engine
    engine = @engines[engine_name]?

    return [] of SearchResult unless engine

    Log.info { "Searching with #{engine_name}: #{query}" }

    if results = engine.search(query, count)
      return results
    end

    [] of SearchResult
  end
end
