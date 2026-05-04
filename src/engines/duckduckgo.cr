require "http/client"
require "uri"
require "lexbor"

class DuckDuckGoEngine < Engine
  def name : String
    "duckduckgo"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("html.duckduckgo.com", tls: true)
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      headers = HTTP::Headers{
        "User-Agent"      => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
        "Referer"         => "https://duckduckgo.com/",
        "Accept-Language" => "en-US,en;q=0.9",
      }

      response = client.get("/html/?q=#{URI.encode_www_form(query)}", headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      if response.status_code == 200 && response.body.includes?("Checking your browser")
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_results(response.body, count)
    rescue ex
      Log.error { "DuckDuckGo search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_results(html : String, count : Int32) : Array(SearchResult)?
    doc = Lexbor.new(html)
    results = [] of SearchResult

    doc.css("div.web-result").each do |node|
      break if results.size >= count

      a = node.css("a.result__a").first?
      next unless a

      title = a.inner_text.strip
      url = decode_url(a.attribute_by("href") || "")
      next if title.empty? || url.empty?

      snip = node.css("a.result__snippet").first?.try(&.inner_text.strip) || ""
      results << SearchResult.new(title, url, snip, name)
    end

    results.empty? ? nil : results
  rescue ex
    Log.error { "DuckDuckGo parse failed: #{ex.message}" }
    nil
  end

  private def decode_url(href : String) : String
    return href unless href.includes?("uddg=")
    encoded = href.split("uddg=").last.split("&").first
    URI.decode_www_form(encoded)
  end
end
