# frozen_string_literal: true

require "time"
require "rrule"
require_relative "../../lib/discourse_automation_topic_with_date/recurring_nth_weekday"

RSpec.describe DiscourseAutomationTopicWithDate::RecurringNthWeekday do
  def paris_time(*args)
    ActiveSupport::TimeZone["Europe/Paris"].local(*args)
  end

  def next_trigger_date(start_date:, now:, ordinal: "third", weekday: "thursday", timezone: "Europe/Paris")
    described_class.next_trigger_date(
      start_date: start_date,
      ordinal: ordinal,
      weekday: weekday,
      timezone: timezone,
      now: now,
    )
  end

  describe ".next_trigger_date" do
    it "returns the start date when it is the chosen occurrence and still in the future" do
      start_date = paris_time(2026, 12, 17, 19, 0)

      expect(next_trigger_date(start_date: start_date, now: paris_time(2026, 12, 5))).to eq(start_date)
    end

    it "skips a start date that is not the chosen occurrence" do
      result = next_trigger_date(start_date: paris_time(2026, 12, 1, 19, 0), now: paris_time(2026, 11, 20))

      expect(result).to eq(paris_time(2026, 12, 17, 19, 0))
    end

    it "returns the next occurrence after now when the start date is in the past" do
      result = next_trigger_date(start_date: paris_time(2026, 12, 17, 19, 0), now: paris_time(2026, 12, 17, 19, 1))

      expect(result).to eq(paris_time(2027, 1, 21, 19, 0))
    end

    it "finds the next occurrence when the start date is years in the past" do
      result = next_trigger_date(start_date: paris_time(2020, 1, 16, 19, 0), now: paris_time(2026, 12, 5))

      expect(result).to eq(paris_time(2026, 12, 17, 19, 0))
    end

    it "keeps the local time of day across daylight saving changes" do
      winter_start_date = paris_time(2026, 12, 17, 19, 0)

      result = next_trigger_date(start_date: winter_start_date, now: paris_time(2027, 5, 21))

      expect(result).to eq(paris_time(2027, 6, 17, 19, 0))
      expect(result.utc.hour).to eq(17)
    end

    it "picks the weekday in the given time zone, not in UTC" do
      # 00:30 on Thursday in Paris is still Wednesday in UTC
      start_date = paris_time(2027, 1, 21, 0, 30)
      expect(start_date.utc.wday).to eq(3)

      result = next_trigger_date(start_date: start_date, now: paris_time(2027, 1, 1))

      expect(result).to eq(start_date)
    end

    it "supports the last occurrence of the month" do
      result =
        next_trigger_date(
          start_date: paris_time(2027, 2, 1, 19, 0),
          now: paris_time(2027, 2, 1),
          ordinal: "last",
          weekday: "friday",
        )

      expect(result).to eq(paris_time(2027, 2, 26, 19, 0))
    end
  end

  describe ".valid_timezone?" do
    it "accepts IANA names" do
      expect(described_class.valid_timezone?("Europe/Paris")).to eq(true)
    end

    it "rejects unknown names" do
      expect(described_class.valid_timezone?("Mars/Olympus_Mons")).to eq(false)
    end

    it "rejects blank values" do
      expect(described_class.valid_timezone?("")).to eq(false)
      expect(described_class.valid_timezone?(nil)).to eq(false)
    end
  end
end
