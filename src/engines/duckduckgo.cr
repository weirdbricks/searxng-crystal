require "http/client"
require "json"

class DuckDuckGoEngine < Engine
  def name : String
    "duckduckgo"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("api.duckduckgo.com")
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      response = client.get("/?q=#{URI.encode_www_form(query)}&format=json")

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      data = JSON.parse(response.body)
      results = [] of SearchResult

      if results_array = data["Results"]?.try(&.as_a?)
        results_array.first(count).each do |item|
          title = item["Title"]?.try(&.as_s) || ""
          url = item["FirstURL"]?.try(&.as_s) || ""
          content = item["Text"]?.try(&.as_s) || ""

          next if url.empty?

          results << SearchResult.new(title, url, content, name)
        end
      end

      results.size > 0 ? results : nil
    rescue ex
      Log.error { "DuckDuckGo search failed: #{ex.message}" }
      nil
    end
  end
end
