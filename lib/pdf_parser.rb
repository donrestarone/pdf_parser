require 'pdf-reader'
require 'json'
require 'csv'
require 'fileutils'

class PdfParser
  METRIC_ALIASES = {
    'recognized revenue' => 'Revenue',
    'total recognized revenue' => 'Revenue',
    'quarterly revenue' => 'Revenue',
    'gross transaction revenue' => 'Revenue',
    'net revenue (take-rate based)' => 'Net Revenue',
    'recognized revenue (transaction)' => 'Transaction Revenue',
    'saas tool fee revenue' => 'SaaS Revenue',
    'platform access revenue' => 'Platform Revenue',
    'implementation services revenue' => 'Implementation Revenue',
    'subscription arr' => 'ARR',
    'annual recurring revenue' => 'ARR',
    'contracted arr' => 'ARR',
    'arr (end of period)' => 'ARR',
    'recognized revenue (usd)' => 'Revenue',
    'net revenue (usd)' => 'Revenue',
    'total billings (usd)' => 'Revenue',
    'quarterly recognized revenue' => 'Revenue',
    'gross margin' => 'Gross Margin',
    'net dollar retention' => 'NDR',
    'net revenue retention (ltm)' => 'NDR',
    'net dollar retention (ltm)' => 'NDR',
    'net pound retention (ltm)' => 'NDR',
    'net revenue retention' => 'NDR',
    'nrr (ltm)' => 'NDR',
    'logo churn (ltm)' => 'Logo Churn',
    'annual logo churn' => 'Logo Churn',
    'logo churn rate (ltm)' => 'Logo Churn',
    'arr growth (yoy)' => 'ARR Growth',
    'expansion arr as % of total arr' => 'Expansion ARR %',
    'arr from existing accounts' => 'Expansion ARR %',
    'total headcount' => 'Headcount',
    'headcount' => 'Headcount',
    'fte' => 'Headcount',
    'cash balance' => 'Cash',
    'cash & equivalents' => 'Cash',
    'cash & restricted cash' => 'Cash',
    'cash and restricted cash' => 'Cash',
    'monthly net burn' => 'Monthly Net Burn',
    'net burn (monthly)' => 'Monthly Net Burn',
    'quarterly net burn' => 'Net Burn',
    'monthly cash burn' => 'Monthly Net Burn',
    'completed shipments' => 'Completed Shipments',
    'active shippers' => 'Active Shippers',
    'active carriers' => 'Active Carriers',
    'on-time delivery rate' => 'On-Time Delivery',
    'average take rate' => 'Take Rate',
    'effective take rate' => 'Take Rate',
    'marketing spend as % of revenue' => 'Marketing % Revenue',
    'support tickets / 1,000 shipments' => 'Support Tickets / 1K',
    'contribution margin / shipment' => 'Contribution Margin/Shipment',
    'total loan book (gross)' => 'Loan Book',
    'active borrowers' => 'Active Borrowers',
    'average loan size' => 'Avg Loan Size',
    'net charge-off rate (ltm)' => 'Charge-off Rate',
    'credit loss rate (ltm)' => 'Charge-off Rate',
    'balance sheet leverage' => 'Leverage',
    'senior covenant headroom' => 'Covenant Headroom',
    'interest expense' => 'Interest Expense',
    'net interest margin' => 'Net Interest Margin',
    'fee & other income' => 'Fee Income',
    'fee & ancillary income' => 'Fee Income',
    'pre-provision operating margin' => 'Pre-Provision Margin',
    'adjusted operating margin' => 'Pre-Provision Margin',
    'provision coverage ratio' => 'Provision Coverage',
    'arr per full-time employee' => 'ARR per FTE',
    'monthly active projects (avg.)' => 'Active Projects',
    'daily active users / licensed seats' => 'DAU % Licensed',
    'total payment volume (tpv)' => 'TPV',
    'active connected platforms' => 'Active Platforms',
    'transactions processed (qtd)' => 'Transactions Processed',
    'avg. transaction size' => 'Avg Transaction Size',
    'payment failure rate' => 'Payment Failure Rate',
    'reconciliation accuracy rate' => 'Reconciliation Accuracy',
    'api uptime (sla: 99.9%)' => 'API Uptime',
    'gross revenue retention (ltm)' => 'Gross Revenue Retention',
    'enterprise accounts (>$100k arr)' => 'Enterprise Accounts',
    'enterprise logos (>$100k arr)' => 'Enterprise Accounts',
    'total paying seats' => 'Paying Seats',
    'total paying accounts' => 'Paying Accounts',
    'total paying entities' => 'Paying Entities',
    'paying entities (platform)' => 'Paying Entities',
    'paying customer logos' => 'Paying Customers',
    'avg. seats per customer' => 'Avg Seats per Customer',
    'module attach rate' => 'Module Attach Rate',
    'avg. modules per account' => 'Module Attach Rate',
    'year-over-year revenue growth' => 'YoY Revenue Growth',
    'yoy revenue growth' => 'YoY Revenue Growth',
    'active subscriptions' => 'Paying Customers',
    'end-of-period arr' => 'ARR',
    'quarterly revenue (recognized)' => 'Revenue',
    'platform revenue (recognized)' => 'Revenue',
    'gross transaction revenue' => 'Revenue',
  }.freeze

  COMPANY_NAMES = [
    # Sagard Portfolio must be first — it contains other company names in its text
    [/Sagard Portfolio/i,        'Portfolio Snapshot'],
    [/Apex Freight Solutions/i,  'Apex Freight'],
    [/FleetLink Logistics/i,     'FleetLink'],
    [/LendBridge Capital/i,      'LendBridge'],
    [/NovaCloud Analytics/i,     'NovaCloud'],
    [/MediSight Data Platform/i, 'MediSight'],
    [/TalentVault/i,             'TalentVault'],
    [/CarbonTrack Analytics/i,   'CarbonTrack'],
    [/CarbonTrack/i,             'CarbonTrack'],
    [/ClearPay Technologies/i,   'ClearPay'],
    [/ConstructIQ Solutions/i,   'ConstructIQ'],
    [/PeopleFlow HR Systems/i,   'PeopleFlow'],
  ].freeze

  CORE_METRICS = %w[
    Revenue ARR Gross Margin NDR Logo Churn Headcount Cash
    Monthly Net Burn
  ].freeze

  attr_reader :directory, :data

  def initialize(directory)
    @directory = directory
    @data = { companies: {}, portfolio_snapshots: [], errors: [] }
  end

  def parse
    pdf_files = Dir.glob(File.join(@directory, '*.pdf')).sort
    puts "Found #{pdf_files.size} PDF files"
    pdf_files.each { |path| parse_pdf(path) }
    self
  end

  private

  def parse_pdf(path)
    filename = File.basename(path)
    puts "  Parsing: #{filename}"
    reader = PDF::Reader.new(path)
    text = reader.pages.map(&:text).join("\n")
    extract_metrics(text, filename)
  rescue => e
    @data[:errors] << { file: filename, error: e.message }
    puts "    ERROR: #{e.message}"
  end

  def extract_metrics(text, filename)
    company = identify_company(text, filename)
    period  = identify_period(text, filename)
    return unless company && period

    if company == 'Portfolio Snapshot'
      @data[:portfolio_snapshots] << {
        file: filename, company: company, period: period,
      }
      extract_portfolio_company_metrics(text, period)
    else
      metrics = extract_metric_pairs(text)
      @data[:companies][company] ||= { periods: {} }
      @data[:companies][company][:periods][period] = metrics
    end
  end

  def identify_company(text, filename)
    COMPANY_NAMES.each { |pattern, name| return name if text.match?(pattern) }
    m = filename.match(/^([A-Za-z]+)_/)
    m ? m[1] : 'Unknown'
  end

  def identify_period(text, filename)
    m = text.match(/Period\s*:?\s*(Q[1-4]\s*20\d{2})/i)
    return m[1].gsub(/\s+/, ' ') if m
    m = text.match(/Quarter Ended\s*:?\s*(Q[1-4]\s*20\d{2})/i)
    return m[1].gsub(/\s+/, ' ') if m
    m = text.match(/(Q[1-4]\s*20\d{2})/)
    return m[1].gsub(/\s+/, ' ') if m
    m = filename.match(/(Q[1-4])[_-](\d{4})/)
    m ? "#{m[1]} #{m[2]}" : 'Unknown'
  end

  def extract_metric_pairs(text)
    metrics = {}
    lines = text.split("\n").map(&:strip)
                .reject { |l| l.empty? || l.match?(/^=== PAGE \d+ ===$/) }

    # Detect multi-column tables: find period header positions
    period_cols = detect_column_periods(lines)

    # Pass 1: keyword-based extraction
    lines.each do |line|
      next if line.length < 3 || line.match?(/^(Metric|KPI|Item|Sector)\b/)
      m = extract_single_metric(line)
      next unless m
      key, value = m
      metrics[normalize_metric(key)] = value
    end

    # Pass 2: table-style (3+ space separated values)
    multi_period = period_cols.uniq.size > 1

    lines.each do |line|
      next unless line.match?(/\d/)
      parts = line.split(/\s{3,}/).map(&:strip).reject(&:empty?)
      next if parts.size < 2

      candidate_metric = parts[0]
      next if candidate_metric.length > 60
      next if candidate_metric.match?(/^Q[1-4]/)

      if multi_period
        col_idx = period_cols.index(period_cols.first)
        val = parts[col_idx + 1] if col_idx
        if val && val.match?(/^[\$\(+]?[0-9,]+\.?\d*[%MBKmbk]?\)?$/)
          n = normalize_metric(candidate_metric)
          metrics[n] = value_only(val) unless metrics.key?(n)
        end
      else
        candidate_val = parts[-1]
        if candidate_val.match?(/^[\$\(+]?[0-9,]+\.?\d*[%MBKmbk]?\)?$/)
          n = normalize_metric(candidate_metric)
          metrics[n] = value_only(candidate_val) unless metrics.key?(n)
        end
      end
    end

    metrics
  end

  def detect_column_periods(lines)
    lines.each_with_object([]) do |line, periods|
      # A table header with column periods has the format "Label  Q2 2025  Q1 2025"
      # where periods appear with significant whitespace before them (not inline in prose).
      # Skip lines that start with "(number)" (footnotes) or where periods
      # are preceded by non-whitespace characters within 5 chars (inline prose).
      next if line.match?(/^\(\d+\)/)
      line.scan(/(Q[1-4]\s*20\d{2})/) do |match|
        start_pos = $~.offset(0)[0]
        # Only count if preceded by 3+ spaces or start of line (table header format)
        prefix = start_pos > 0 ? line[start_pos - 1] : ' '
        periods << match[0].gsub(/\s+/, ' ') if prefix == ' '
      end
    end
  end

  def extract_single_metric(line)
    line_clean = line.gsub(/[–—]/, '-').gsub(/\s+/, ' ').strip

    METRIC_ALIASES.each_key do |keyword|
      m = line_clean.match(/\b#{Regexp.escape(keyword)}\b/i) rescue nil
      next unless m

      after = line_clean[m.end(0)..]
      val = extract_number_from_string(after)
      return [keyword, val] if val
    end

    nil
  end

  def extract_number_from_string(str)
    return nil if str.nil? || str.empty?
    str = str.strip
    return nil if str.match?(/^\s*\.\.\.\s*$/)
    return nil if str.match?(/^\s*[–—-]\s*$/)

    # Parenthesized negative: ($0.75M)
    m = str.match(/^\s*\(\s*\$?\s*([0-9,]+\.?\d*)\s*([%MBKmbk]?)\)\s*$/)
    if m
      num = m[1].gsub(',', '')
      suffix = (m[2] || '').strip
      return "(#{num}#{suffix})"
    end

    # Positive: $8.4M, 78%, 14.3, 43 bps
    m = str.match(/^\s*\+?\s*\$?\s*([0-9,]+\.?\d*)\s*(%|[MBKmbk]|bps)?\s*\)?\s*$/)
    if m
      num = m[1].gsub(',', '')
      suffix = (m[2] || '').strip
      return suffix.empty? ? num : "#{num}#{suffix}"
    end

    nil
  end

  def value_only(val)
    val.sub(/^\+/, '')
  end

  def normalize_metric(raw_name)
    key = raw_name.downcase.gsub(/[–—]/, '-').strip
    METRIC_ALIASES[key] || raw_name.strip
  end

  PORTFOLIO_HEADER_RE = /
    \n
    (?=
      (?:NovaCloud\ Analytics|MediSight\ Data\ Platform|TalentVault|CarbonTrack)
      .*?\|
    )
  /x.freeze

  def extract_portfolio_company_metrics(text, period)
    blocks = text.split(PORTFOLIO_HEADER_RE)
    blocks.shift if blocks.first && !blocks.first.match?(/NovaCloud|MediSight|TalentVault|CarbonTrack/)

    blocks.each do |block|
      next if block.strip.empty?

      # Find which company this block belongs to by checking which company
      # name appears earliest in the block text
      best_name = nil
      best_pos = nil
      COMPANY_NAMES.each do |pattern, name|
        next if name == 'Portfolio Snapshot'
        m = block.match(pattern)
        next unless m
        pos = m.offset(0)[0]
        if best_pos.nil? || pos < best_pos
          best_pos = pos
          best_name = name
        end
      end

      next unless best_name

      metrics = extract_metric_pairs(block)
      @data[:companies][best_name] ||= { periods: {} }
      existing = @data[:companies][best_name][:periods][period] || {}
      metrics.each { |k, v| existing[k] = v unless existing.key?(k) }
      @data[:companies][best_name][:periods][period] = existing
    end
  end

  public

  def to_h
    @data
  end

  def to_json(path = 'output/all_metrics.json')
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, JSON.pretty_generate(@data))
    puts "Wrote #{path}"
  end

  def to_csv(path = 'output/metrics_summary.csv')
    FileUtils.mkdir_p(File.dirname(path))
    all_companies = @data[:companies].keys.sort
    all_periods = all_companies.flat_map { |c| @data[:companies][c][:periods].keys }.uniq.sort
    all_metrics = all_companies.flat_map { |c|
      @data[:companies][c][:periods].values.flat_map(&:keys)
    }.uniq.sort

    CSV.open(path, 'w') do |csv|
      csv << ['Company', 'Period'] + all_metrics
      all_companies.each do |company|
        @data[:companies][company][:periods].keys.sort.each do |period|
          row = [company, period]
          all_metrics.each { |m| row << (@data[:companies][company][:periods][period][m] || '') }
          csv << row
        end
      end
    end
    puts "Wrote #{path}"
  end

  def to_company_csv(output_dir = 'output/by_company')
    FileUtils.mkdir_p(output_dir)
    @data[:companies].each do |company, info|
      periods = info[:periods]
      next if periods.empty?
      all_metrics = periods.values.flat_map(&:keys).uniq
      path = File.join(output_dir, "#{company.downcase.gsub(/\s+/, '_')}.csv")
      CSV.open(path, 'w') do |csv|
        csv << ['Period'] + all_metrics
        periods.keys.sort.each do |period|
          row = [period]
          all_metrics.each { |m| row << (info[:periods][period][m] || '') }
          csv << row
        end
      end
      puts "Wrote #{path}"
    end
  end

  def print_summary
    puts "\n#{'=' * 60}"
    puts 'PARSING SUMMARY'
    puts '=' * 60
    puts "Companies found: #{@data[:companies].keys.size}"
    @data[:companies].keys.sort.each do |company|
      info = @data[:companies][company]
      puts "  #{company}: #{info[:periods].keys.size} period(s)"
      info[:periods].keys.sort.each do |period|
        m = info[:periods][period]
        core_count = m.keys.count { |k| CORE_METRICS.include?(k) }
        puts "    #{period}: #{m.size} metrics (#{core_count} core)"
      end
    end
    if @data[:portfolio_snapshots].any?
      puts "\nPortfolio Snapshots: #{@data[:portfolio_snapshots].size}"
    end
    if @data[:errors].any?
      puts "\nErrors: #{@data[:errors].size}"
      @data[:errors].each { |e| puts "  #{e[:file]}: #{e[:error]}" }
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  dir = ARGV[0] || 'pdfs'
  unless Dir.exist?(dir)
    puts "Error: directory '#{dir}' not found"
    exit 1
  end

  parser = PdfParser.new(dir)
  parser.parse
  parser.print_summary
  parser.to_json('output/all_metrics.json')
  parser.to_csv('output/metrics_summary.csv')
  parser.to_company_csv('output/by_company')
  puts "\nDone. Output written to output/ directory."
end
