require "uri"
require "json"

# Bing engine using a real headless Firefox browser via Marionette.
# Falls back gracefully (returns nil) if the browser session fails or
# Bing serves a bot-detection wall.
class BingMarionetteEngine < Engine
  EXTRACT_SCRIPT = <<-JS
    return Array.from(document.querySelectorAll("li.b_algo"))
      .slice(0, arguments[0])
      .map(el => {
        const a = el.querySelector("h2 a");
        const p = el.querySelector(".b_lineclamp2, .b_lineclamp3, .b_lineclamp4") ||
                  el.querySelector("p");
        return {
          title:   a ? a.innerText.trim() : "",
          url:     a ? a.href : "",
          snippet: p ? p.innerText.trim() : ""
        };
      })
      .filter(r => r.title.length > 0 && r.url.startsWith("http"));
  JS

  WAIT_SCRIPT = "return document.querySelectorAll('li.b_algo').length > 0"

  def name : String
    "bing_marionette"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    BrowserSession.with_session do |session|
      session.navigate("https://www.bing.com/search?q=#{URI.encode_www_form(query)}&count=#{count}")

      # Wait up to 8s for results to render
      deadline = Time.utc + 8.seconds
      loop do
        break if session.execute_script(WAIT_SCRIPT).as_bool? == true
        break if Time.utc > deadline
        sleep 0.5.seconds
      end

      data = session.execute_script(EXTRACT_SCRIPT, [count])
      arr = data.as_a? || [] of JSON::Any
      return nil if arr.empty?

      results = [] of SearchResult
      arr.each do |item|
        title = item["title"]?.try(&.as_s) || ""
        url   = item["url"]?.try(&.as_s) || ""
        snip  = item["snippet"]?.try(&.as_s) || ""
        next if title.empty? || url.empty?
        results << SearchResult.new(title, url, snip, name)
      end

      results.empty? ? nil : results
    end
  rescue ex
    Log.error { "BingMarionette search failed: #{ex.message}" }
    nil
  end
end
