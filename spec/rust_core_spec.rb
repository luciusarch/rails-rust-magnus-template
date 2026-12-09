require "rails_helper"

RSpec.describe RustCore do
  it "responds to health_check from Rust" do
    expect(described_class.health_check("Rails")).to eq("RustCore aktif! Merhaba, Rails.")
  end

  it "computes parallel sum of squares via Rayon" do
    expect(described_class.parallel_sum_of_squares([1, 2, 3, 4])).to eq(30)
  end
end
