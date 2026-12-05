# frozen_string_literal: true

require "time"
require "active_support"
require "active_support/core_ext/time"
require "active_support/core_ext/string/zones"
require_relative "../../lib/discourse_automation_topic_with_date/event_date"

RSpec.describe DiscourseAutomationTopicWithDate::EventDate do
  describe ".compute" do
    it "returns the posting date when there are no days in advance" do
      result =
        described_class.compute(
          posting_time: Time.utc(2027, 1, 21, 18, 0),
          timezone: "Europe/Paris",
          days_in_advance: 0,
        )

      expect(result).to eq(Date.new(2027, 1, 21))
    end

    it "adds the days in advance to the posting date" do
      result =
        described_class.compute(
          posting_time: Time.utc(2027, 1, 18, 18, 0),
          timezone: "Europe/Paris",
          days_in_advance: 3,
        )

      expect(result).to eq(Date.new(2027, 1, 21))
    end

    it "takes the posting date in the time zone, not in UTC" do
      # 00:30 on January 21st in Paris is still January 20th in UTC
      result =
        described_class.compute(
          posting_time: Time.utc(2027, 1, 20, 23, 30),
          timezone: "Europe/Paris",
          days_in_advance: 0,
        )

      expect(result).to eq(Date.new(2027, 1, 21))
    end

    it "accepts a posting time given as a string" do
      result =
        described_class.compute(
          posting_time: "2027-01-20T23:30:00Z",
          timezone: "Europe/Paris",
          days_in_advance: 0,
        )

      expect(result).to eq(Date.new(2027, 1, 21))
    end
  end

  describe ".valid_days_in_advance?" do
    it "accepts blank values" do
      expect(described_class.valid_days_in_advance?(nil)).to eq(true)
      expect(described_class.valid_days_in_advance?("")).to eq(true)
    end

    it "accepts non-negative integers" do
      expect(described_class.valid_days_in_advance?("0")).to eq(true)
      expect(described_class.valid_days_in_advance?("3")).to eq(true)
      expect(described_class.valid_days_in_advance?(3)).to eq(true)
    end

    it "rejects anything else" do
      expect(described_class.valid_days_in_advance?("-1")).to eq(false)
      expect(described_class.valid_days_in_advance?("three")).to eq(false)
      expect(described_class.valid_days_in_advance?("1.5")).to eq(false)
    end
  end
end
