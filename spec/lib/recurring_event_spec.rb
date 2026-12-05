# frozen_string_literal: true

require "time"
require "rrule"
require_relative "../../lib/discourse_automation_topic_with_date/event_date"
require_relative "../../lib/discourse_automation_topic_with_date/recurring_event"

RSpec.describe DiscourseAutomationTopicWithDate::RecurringEvent do
  def paris_time(*args)
    ActiveSupport::TimeZone["Europe/Paris"].local(*args)
  end

  def next_trigger_date(
    start_date:,
    now:,
    repeats: "monthly_same_occurrence",
    weeks_interval: nil,
    timezone: "Europe/Paris",
    days_in_advance: 0
  )
    described_class.next_trigger_date(
      start_date: start_date,
      repeats: repeats,
      weeks_interval: weeks_interval,
      timezone: timezone,
      days_in_advance: days_in_advance,
      now: now,
    )
  end

  describe ".next_trigger_date" do
    context "when repeating monthly" do
      it "returns the start date when it is the chosen occurrence and still in the future" do
        start_date = paris_time(2026, 12, 17, 19, 0)

        expect(next_trigger_date(start_date: start_date, now: paris_time(2026, 12, 5))).to eq(start_date)
      end

      it "repeats on the start date's occurrence of its weekday" do
        # December 3rd 2026 is the 1st Thursday of the month
        result = next_trigger_date(start_date: paris_time(2026, 12, 3, 19, 0), now: paris_time(2026, 12, 4))

        expect(result).to eq(paris_time(2027, 1, 7, 19, 0))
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

      it "takes the weekday and the occurrence in the given time zone, not in UTC" do
        # 00:30 on Thursday April 15th 2027 in Paris, the 3rd Thursday, is
        # still Wednesday April 14th in UTC, the 2nd Wednesday.
        start_date = paris_time(2027, 4, 15, 0, 30)
        expect(start_date.utc.wday).to eq(3)

        result = next_trigger_date(start_date: start_date, now: paris_time(2027, 4, 16))

        expect(result).to eq(paris_time(2027, 5, 20, 0, 30))
      end

      it "supports the last occurrence of the month" do
        result =
          next_trigger_date(
            start_date: paris_time(2027, 2, 26, 19, 0),
            now: paris_time(2027, 2, 1),
            repeats: "monthly_last",
          )

        expect(result).to eq(paris_time(2027, 2, 26, 19, 0))
      end
    end

    context "when repeating every N weeks" do
      it "repeats every N weeks from the start date" do
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 7, 19, 0),
            now: paris_time(2027, 1, 8),
            repeats: "weekly",
            weeks_interval: "2",
          )

        expect(result).to eq(paris_time(2027, 1, 21, 19, 0))
      end

      it "repeats every week when the number of weeks is blank" do
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 7, 19, 0),
            now: paris_time(2027, 1, 8),
            repeats: "weekly",
            weeks_interval: "",
          )

        expect(result).to eq(paris_time(2027, 1, 14, 19, 0))
      end

      it "keeps counting from the start date when it is far in the past" do
        result =
          next_trigger_date(
            start_date: paris_time(2026, 1, 1, 19, 0),
            now: paris_time(2027, 1, 1),
            repeats: "weekly",
            weeks_interval: "2",
          )

        # 2026-01-01 + 54 weeks
        expect(result).to eq(paris_time(2027, 1, 14, 19, 0))
      end

      it "triggers the days in advance before the event" do
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 7, 19, 0),
            now: paris_time(2027, 1, 8),
            repeats: "weekly",
            weeks_interval: "2",
            days_in_advance: 3,
          )

        expect(result).to eq(paris_time(2027, 1, 18, 19, 0))
      end
    end

    context "with days in advance" do
      it "triggers that many days before the occurrence" do
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 21, 19, 0),
            now: paris_time(2027, 1, 1),
            days_in_advance: 3,
          )

        expect(result).to eq(paris_time(2027, 1, 18, 19, 0))
      end

      it "stays relative to the occurrence in months where a fixed weekday offset would not" do
        # April 2027 starts on a Thursday: its 3rd Thursday is the 15th, but
        # its 3rd Monday is the 19th, so "3rd Monday + 3 days" would give the
        # 22nd.
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 21, 19, 0),
            now: paris_time(2027, 3, 20),
            days_in_advance: 3,
          )

        expect(result).to eq(paris_time(2027, 4, 12, 19, 0))
      end

      it "can trigger in the month before the occurrence" do
        # January 4th 2027 is the 1st Monday of the month
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 4, 19, 0),
            now: paris_time(2027, 1, 20),
            repeats: "monthly_same_occurrence",
            days_in_advance: 5,
          )

        expect(result).to eq(paris_time(2027, 1, 27, 19, 0))
      end

      it "skips an occurrence whose trigger time has already passed" do
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 21, 19, 0),
            now: paris_time(2027, 1, 19),
            days_in_advance: 3,
          )

        expect(result).to eq(paris_time(2027, 2, 15, 19, 0))
      end

      it "keeps the local time of day when the advance crosses a daylight saving change" do
        # Paris switches to summer time on March 28th 2027. January 7th 2027
        # is the 1st Thursday of the month.
        result =
          next_trigger_date(
            start_date: paris_time(2027, 1, 7, 19, 0),
            now: paris_time(2027, 3, 20),
            repeats: "monthly_same_occurrence",
            days_in_advance: 7,
          )

        expect(result).to eq(paris_time(2027, 3, 25, 19, 0))
      end
    end
  end

  describe ".start_date_error" do
    def start_date_error(start_date, repeats)
      described_class.start_date_error(start_date: start_date, repeats: repeats, timezone: "Europe/Paris")
    end

    it "accepts any start date when repeating every N weeks" do
      expect(start_date_error(paris_time(2026, 12, 29, 19, 0), "weekly")).to be_nil
    end

    it "accepts the 1st to 4th occurrence of a weekday when repeating on the same occurrence" do
      expect(start_date_error(paris_time(2026, 12, 3, 19, 0), "monthly_same_occurrence")).to be_nil
      expect(start_date_error(paris_time(2026, 12, 24, 19, 0), "monthly_same_occurrence")).to be_nil
    end

    it "rejects a 5th occurrence when repeating on the same occurrence" do
      # December 29th 2026 is the 5th Tuesday of the month
      expect(start_date_error(paris_time(2026, 12, 29, 19, 0), "monthly_same_occurrence")).to eq(
        :fifth_occurrence,
      )
    end

    it "accepts the last occurrence of a weekday when repeating on the last occurrence" do
      expect(start_date_error(paris_time(2026, 12, 29, 19, 0), "monthly_last")).to be_nil
      # February 26th 2027 is both the 4th and the last Friday
      expect(start_date_error(paris_time(2027, 2, 26, 19, 0), "monthly_last")).to be_nil
    end

    it "rejects a start date that is not the last occurrence when repeating on the last occurrence" do
      expect(start_date_error(paris_time(2026, 12, 22, 19, 0), "monthly_last")).to eq(
        :not_last_occurrence,
      )
    end

    it "takes the occurrence in the given time zone, not in UTC" do
      # 00:30 on Monday February 1st 2027 in Paris, the 1st Monday, is still
      # Sunday January 31st in UTC, the 5th Sunday.
      start_date = paris_time(2027, 2, 1, 0, 30)

      expect(start_date_error(start_date, "monthly_same_occurrence")).to be_nil
    end
  end

  describe ".valid_weeks_interval?" do
    it "accepts blank values" do
      expect(described_class.valid_weeks_interval?(nil)).to eq(true)
      expect(described_class.valid_weeks_interval?("")).to eq(true)
    end

    it "accepts positive integers" do
      expect(described_class.valid_weeks_interval?("1")).to eq(true)
      expect(described_class.valid_weeks_interval?("2")).to eq(true)
      expect(described_class.valid_weeks_interval?(2)).to eq(true)
    end

    it "rejects anything else" do
      expect(described_class.valid_weeks_interval?("0")).to eq(false)
      expect(described_class.valid_weeks_interval?("-1")).to eq(false)
      expect(described_class.valid_weeks_interval?("two")).to eq(false)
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
