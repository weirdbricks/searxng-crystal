require "http/client"
require "lexbor"

class DuckDuckGoEngine < Engine
  VQD_CACHE = {} of String => {String, Time}
  VQD_LOCK = Mutex.new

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
        "User-Agent"    => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
        "Referer"       => "https://duckduckgo.com/",
        "Accept-Language" => "en-US,en;q=0.9",
      }

      url = "/html/?q=#{URI.encode_www_form(query)}"
      response = client.get(url, headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      if response.status_code == 200 && response.body.includes?("Checking your browser")
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      results = parse_html_results(response.body, count)
      Log.debug { "DuckDuckGo: parsed #{results.try(&.size) || 0} results" }
      results
    rescue ex
      Log.error { "DuckDuckGo search failed: #{ex.message}" }
      nil
    end
  end

  private def get_vqd(query : String) : String?
    VQD_LOCK.synchronize do
      if cached = VQD_CACHE[query]?
        token, expiry = cached
        if Time.utc < expiry
          Log.debug { "DuckDuckGo: using cached VQD token" }
          return token
        end
      end

      Log.debug { "DuckDuckGo: fetching fresh VQD token" }
      # Fetch fresh VQD token
      client = HTTP::Client.new("duckduckgo.com", tls: true)
      client.read_timeout = 10.seconds

      headers = HTTP::Headers{
        "User-Agent" => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
      }

      response = client.get("/?q=#{URI.encode_www_form(query)}", headers: headers)
      Log.debug { "DuckDuckGo: VQD fetch response: #{response.status_code}" }

      # Handle redirect if needed
      if response.status_code == 302 || response.status_code == 301
        if location = response.headers["Location"]?
          Log.debug { "DuckDuckGo: following redirect to #{location[0..40]}..." }
          uri = URI.parse(location)
          client2 = HTTP::Client.new(uri.host || "duckduckgo.com", tls: true)
          response = client2.get(uri.path + (uri.query ? "?#{uri.query}" : ""), headers: headers)
          Log.debug { "DuckDuckGo: redirect response: #{response.status_code}" }
        end
      end

      return nil unless response.status_code == 200

      # Extract vqd from response body
      if response.body.includes?("\"vqd\":\"")
        if match = response.body.match(/\"vqd\":\"([a-zA-Z0-9\-_]+)\"/)
          vqd = match[1]
          VQD_CACHE[query] = {vqd, Time.utc + 1.hour}
          Log.debug { "DuckDuckGo: extracted VQD token: #{vqd[0..10]}..." }
          return vqd
        end
      end

      Log.debug { "DuckDuckGo: no VQD token found in response" }
      nil
    end
  end

  private def parse_html_results(html : String, count : Int32) : Array(SearchResult)?
    results = [] of SearchResult

    begin
      # Simple regex-based parsing since lexbor CSS selector API is limited
      # Extract results from: <div class="web-result">...<a class="result__a" href="...">title</a>...<a class="result__snippet">content</a>

      pattern = /<div[^>]*class="web-result"[^>]*>.*?<\/div>/m
      html.scan(pattern).first(count).each do |match|
        result_html = match[0]

        # Extract title and URL
        title_match = result_html.match(/<a[^>]*class="result__a"[^>]*href="([^"]*)"[^>]*>([^<]*)<\/a>/m)
        next unless title_match

        url = title_match[1].strip
        title = title_match[2].strip.gsub(/<[^>]*>/, "")
        next if url.empty? || title.empty?

        # Extract snippet
        snippet_match = result_html.match(/<a[^>]*class="result__snippet"[^>]*>([^<]*)<\/a>/m)
        content = snippet_match.try { |m| m[1].strip } || ""

        results << SearchResult.new(title, url, content, name)
      end

      results.size > 0 ? results : nil
    rescue ex
      Log.error { "DuckDuckGo HTML parsing failed: #{ex.message}" }
      nil
    end
  end
end
