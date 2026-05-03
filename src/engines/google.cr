require "http/client"
require "uri"

class GoogleEngine < Engine
  def name : String
    "google"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("www.google.com", tls: true)
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      headers = HTTP::Headers{
        "User-Agent"      => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36",
        "Accept-Language" => "en-US,en;q=0.9",
        "Referer"         => "https://www.google.com/",
      }

      url = "/search?q=#{URI.encode_www_form(query)}&num=#{count}"
      response = client.get(url, headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      if response.status_code == 200 && response.body.includes?("unusual traffic")
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_google_results(response.body, count)
    rescue ex
      Log.error { "Google search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_google_results(html : String, count : Int32) : Array(SearchResult)?
    results = [] of SearchResult

    begin
      # Extract result containers - look for divs with data-ved attribute
      # Google results are typically in <div data-ved="...">
      pattern = /<div[^>]*data-ved[^>]*>.*?<\/div>/m
      containers = html.scan(pattern).first(count * 2)

      Log.info { "Google: found #{containers.size} potential containers" }

      containers.first(count).each do |match|
        container_html = match[0]

        # Extract the main result link and title
        # Google uses <a href="..."><h3>...</h3></a> pattern
        if link_match = container_html.match(/<a[^>]*href="([^"]*)"[^>]*>\s*<h3[^>]*>([^<]*)<\/h3>/)
          url = link_match[1].strip
          title = link_match[2].strip.gsub(/<[^>]*>/, "")

          # Skip non-http URLs and result metadata
          next unless url.starts_with?("http")
          next if url.includes?("google.com")
          next if title.empty? || title.size < 3

          # Extract snippet - usually in <span> or <div> near the title
          snippet = ""
          if snippet_match = container_html.match(/<span[^>]*class="[^"]*st[^"]*"[^>]*>(.*?)<\/span>/)
            snippet = snippet_match[1].strip.gsub(/<[^>]*>/, "").gsub(/\s+/, " ")
          end

          Log.debug { "Google result: #{title[0..50]} -> #{url[0..50]}" }
          results << SearchResult.new(title, url, snippet, name)
        end
      end

      Log.info { "Google: parsed #{results.size} results" }
      results.size > 0 ? results : nil
    rescue ex
      Log.error { "Google HTML parsing failed: #{ex.message}" }
      nil
    end
  end
end
