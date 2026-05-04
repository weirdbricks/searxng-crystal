require "http/client"
require "uri"
require "lexbor"

class BingEngine < Engine
  def name : String
    "bing"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("www.bing.com", tls: true)
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      headers = HTTP::Headers{
        "User-Agent"      => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
        "Accept-Language" => "en-US,en;q=0.9",
      }

      response = client.get("/search?q=#{URI.encode_www_form(query)}&count=#{count}", headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_results(response.body, count)
    rescue ex
      Log.error { "Bing search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_results(html : String, count : Int32) : Array(SearchResult)?
    doc = Lexbor.new(html)
    results = [] of SearchResult

    doc.css("li.b_algo").each do |node|
      break if results.size >= count

      a = node.css("h2 a").first?
      next unless a

      title = a.inner_text.strip
      next if title.empty?

      # cite holds the display URL; fall back to the actual href
      url = node.css("cite").first?.try(&.inner_text.strip) || a.attribute_by("href") || ""
      next if url.empty?

      snip = (node.css("p.b_lineclamp2").first? ||
              node.css("p.b_lineclamp3").first? ||
              node.css("p.b_lineclamp4").first? ||
              node.css("p").first?).try(&.inner_text.strip) || ""

      results << SearchResult.new(title, url, snip, name)
    end

    results.empty? ? nil : results
  rescue ex
    Log.error { "Bing parse failed: #{ex.message}" }
    nil
  end
end
