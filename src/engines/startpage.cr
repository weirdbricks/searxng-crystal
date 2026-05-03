require "http/client"
require "json"
require "uri"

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

      url = "/sp/search?query=#{URI.encode_www_form(query)}&num=#{count}"
      response = client.get(url, headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      parse_startpage_results(response.body, count)
    rescue ex
      Log.error { "Startpage search failed: #{ex.message}" }
      nil
    end
  end

  private def parse_startpage_results(html : String, count : Int32) : Array(SearchResult)?
    results = [] of SearchResult

    begin
      # Startpage embeds JSON in React component - extract it
      # Pattern: React.createElement(UIStartpage.AppSerp..., {...})
      # We need to find the JSON data between the delimiters

      # Look for alternative patterns where JSON might be embedded
      # Startpage might use window.store = {...} or other patterns
      json_match = html.match(/window\.store\s*=\s*(\{.*?\});/m)

      unless json_match
        # Try finding React component data
        json_start = html.index("React.createElement(UIStartpage.AppSerp")
        unless json_start
          Log.debug { "Startpage: no React component or window.store found" }
          return nil
        end

        # Find the opening brace after the delimiter
        start_idx = html.index("{", json_start)
        return nil unless start_idx

        # Extract JSON by finding matching braces, with better handling
        brace_count = 0
        end_idx = start_idx
        in_string = false
        escape_next = false

        html[start_idx..].each_char do |char|
          if escape_next
            escape_next = false
            end_idx += 1
            next
          end

          case char
          when '\\'
            escape_next = true
          when '"'
            in_string = !in_string
          when '{'
            brace_count += 1 unless in_string
          when '}'
            unless in_string
              brace_count -= 1
              end_idx += 1
              break if brace_count == 0
            end
          end
          end_idx += 1
        end

        json_str = html[start_idx...end_idx]
      else
        json_str = json_match[1]
      end

      Log.debug { "Startpage: extracted JSON (#{json_str.size} bytes)" }

      begin
        data = JSON.parse(json_str)

        # Navigate the JSON structure: render -> presenter -> regions -> mainline
        if render = data["render"]?.try(&.as_h?)
          if presenter = render["presenter"]?.try(&.as_h?)
            if regions = presenter["regions"]?.try(&.as_h?)
              if mainline = regions["mainline"]?.try(&.as_a?)
                # Process each category in mainline
                mainline.first(count * 2).each do |category|
                  cat_h = category.as_h?
                  next unless cat_h

                  # Only process web results
                  display_type = cat_h["display_type"]?.try(&.as_s)
                  next unless display_type == "web"

                  # Extract results from this category
                  if cat_results = cat_h["results"]?.try(&.as_a?)
                    cat_results.first(count).each do |item|
                      item_h = item.as_h?
                      next unless item_h

                      title = item_h["title"]?.try(&.as_s) || ""
                      url = item_h["clickUrl"]?.try(&.as_s) || ""
                      description = item_h["description"]?.try(&.as_s) || ""

                      next if url.empty? || title.empty?

                      Log.debug { "Startpage result: #{title[0..50]} -> #{url[0..50]}" }
                      results << SearchResult.new(title, url, description, name)

                      break if results.size >= count
                    end
                  end

                  break if results.size >= count
                end
              end
            end
          end
        end
      rescue json_err
        Log.error { "Startpage JSON parsing failed: #{json_err.message}" }
        return nil
      end

      Log.info { "Startpage: parsed #{results.size} results" }
      results.size > 0 ? results : nil
    rescue ex
      Log.error { "Startpage parsing failed: #{ex.message}" }
      nil
    end
  end
end
