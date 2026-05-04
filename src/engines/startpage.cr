require "http/client"
require "uri"
require "lexbor"

class StartpageEngine < Engine
  def name : String
    "startpage"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("www.startpage.com", tls: true)
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      headers = HTTP::Headers{
        "User-Agent"      => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36",
        "Accept-Language" => "en-US,en;q=0.9",
        "Referer"         => "https://www.startpage.com/",
      }

      response = client.get("/sp/search?query=#{URI.encode_www_form(query)}", headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_results(response.body, count)
    rescue ex
      Log.error { "Startpage search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_results(html : String, count : Int32) : Array(SearchResult)?
    doc = Lexbor.new(html)
    results = [] of SearchResult

    doc.css("div.result").each do |node|
      break if results.size >= count

      # First anchor with an external http URL is the result link
      a = node.css("a").to_a.find { |el| (el.attribute_by("href") || "").starts_with?("http") }
      next unless a

      url = a.attribute_by("href") || ""
      h = node.css("h3").first? || node.css("h2").first?
      title = h.try(&.inner_text.strip) || a.inner_text.strip
      next if url.empty? || title.empty?

      snip = node.css("p").first?.try(&.inner_text.strip) || ""
      results << SearchResult.new(title, url, snip, name)
    end

    results.empty? ? nil : results
  rescue ex
    Log.error { "Startpage parse failed: #{ex.message}" }
    nil
  end
end
