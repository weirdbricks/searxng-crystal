require "http/client"
require "uri"
require "lexbor"

class YahooEngine < Engine
  def name : String
    "yahoo"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("search.yahoo.com", tls: true)
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      headers = HTTP::Headers{
        "User-Agent"      => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36",
        "Accept-Language" => "en-US,en;q=0.9",
      }

      response = client.get("/search?p=#{URI.encode_www_form(query)}", headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_results(response.body, count)
    rescue ex
      Log.error { "Yahoo search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_results(html : String, count : Int32) : Array(SearchResult)?
    doc = Lexbor.new(html)
    results = [] of SearchResult

    doc.css("div.algo").each do |node|
      break if results.size >= count

      title = node.css("h3.title").first?.try(&.inner_text.strip) || ""
      next if title.empty?

      # Yahoo wraps the real URL in a /RU=<encoded>/ segment of the tracking redirect
      url_a = node.css("a.d-ib").first?
      next unless url_a
      raw = url_a.attribute_by("href") || ""
      url = if m = raw.match(/\/RU=([^\/]+)\//)
        URI.decode_www_form(m[1])
      else
        raw
      end
      next if url.empty?

      snip = node.css("p.fc-dustygray").first?.try(&.inner_text.strip) || ""

      results << SearchResult.new(title, url, snip, name)
    end

    results.empty? ? nil : results
  rescue ex
    Log.error { "Yahoo parse failed: #{ex.message}" }
    nil
  end
end
