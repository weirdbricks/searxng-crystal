require "http/client"
require "uri"
require "lexbor"

class BraveEngine < Engine
  def name : String
    "brave"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("search.brave.com", tls: true)
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      headers = HTTP::Headers{
        "User-Agent"      => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36",
        "Accept"          => "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language" => "en-US,en;q=0.9",
      }

      response = client.get("/search?q=#{URI.encode_www_form(query)}&source=web", headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_results(response.body, count)
    rescue ex
      Log.error { "Brave search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_results(html : String, count : Int32) : Array(SearchResult)?
    doc = Lexbor.new(html)
    results = [] of SearchResult

    doc.css(".snippet .result-content").each do |node|
      break if results.size >= count

      a = node.css("a").first?
      next unless a

      url = a.attribute_by("href") || ""
      next unless url.starts_with?("http")

      title = node.css("div.title").first?.try(&.inner_text.strip) || ""
      next if title.empty?

      # generic-snippet may start with a date prefix ("February 26, 2026 - ...")
      snip = node.css("div.generic-snippet").first?.try(&.inner_text.strip) || ""
      snip = snip.sub(/\A[\w\s,]+\d{4}\s*-\s*/, "") if snip.includes?(" - ")

      results << SearchResult.new(title, url, snip, name)
    end

    results.empty? ? nil : results
  rescue ex
    Log.error { "Brave parse failed: #{ex.message}" }
    nil
  end
end
