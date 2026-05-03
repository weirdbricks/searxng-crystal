require "http/client"
require "uri"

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

      url = "/search?q=#{URI.encode_www_form(query)}&count=#{count}"
      response = client.get(url, headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_bing_results(response.body, count)
    rescue ex
      Log.error { "Bing search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_bing_results(html : String, count : Int32) : Array(SearchResult)?
    results = [] of SearchResult

    begin
      # Extract result containers
      result_pattern = /<li[^>]*class="b_algo"[^>]*>.*?<\/li>/m
      result_matches = html.scan(result_pattern)

      Log.info { "Bing: found #{result_matches.size} result containers" }

      result_matches.first(count).each do |match|
        result_html = match[0]

        # Extract title and URL from <h2><a> tag
        # Note: titles may contain nested tags like <strong>, so we use .*? to match anything
        if title_match = result_html.match(/<h2[^>]*>\s*<a[^>]*href="([^"]*)"[^>]*>(.*?)<\/a>/m)
          url = title_match[1]
          title = title_match[2].strip.gsub(/<[^>]*>/, "")

          # Extract snippet from <p class="b_lineclamp2"> or similar pattern
          snippet = ""
          if snippet_match = result_html.match(/<p[^>]*class="[^"]*b_lineclamp[^"]*"[^>]*>(.*?)<\/p>/m)
            snippet = snippet_match[1].strip.gsub(/<[^>]*>/, "").gsub(/\s+/, " ")
          end

          next if url.empty? || title.empty?

          Log.debug { "Bing result: #{title[0..50]} -> #{url[0..50]}" }
          results << SearchResult.new(title, url, snippet, name)
        end
      end

      Log.info { "Bing: parsed #{results.size} results" }
      results.size > 0 ? results : nil
    rescue ex
      Log.error { "Bing HTML parsing failed: #{ex.message}" }
      nil
    end
  end
end
