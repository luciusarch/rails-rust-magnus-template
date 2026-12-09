require "rails_helper"
require "tempfile"
require "yaml"
require "zlib"

RSpec.describe "Active Storage & Image Processing Compatibility" do
  def png_chunk(type, data)
    crc = Zlib.crc32(type.b + data)
    [ data.bytesize, type, data, crc ].pack("NA4A*N")
  end

  def build_synthetic_png(width:, height:)
    scanlines = Array.new(height) do |y|
      row_pixels = Array.new(width) { |x| [ (x * 15) & 0xff, (y * 15) & 0xff, 180 ].pack("C3") }.join.b
      "\x00".b + row_pixels
    end.join.b

    ihdr = [ width, height, 8, 2, 0, 0, 0 ].pack("N2C5")
    idat = Zlib::Deflate.deflate(scanlines)

    "\x89PNG\r\n\x1A\n".b +
      png_chunk("IHDR", ihdr) +
      png_chunk("IDAT", idat) +
      png_chunk("IEND", "".b)
  end

  it "IT-029: initializes Active Storage with the Vips transformer and native libvips runtime" do
    expect(Rails.application.config.active_storage.variant_processor).to eq(:vips)
    expect(ActiveStorage.variant_transformer).to eq(ActiveStorage::Transformers::Vips)

    expect { require "vips" }.not_to raise_error
    expect { require "image_processing/vips" }.not_to raise_error
    expect(Vips::VERSION).to be_a(String).and(be_present)
    expect(Vips::LIBRARY_VERSION).to be_a(String).and(be_present)
  end

  it "IT-030: processes a synthetic PNG through ActiveStorage::Variation with expected dimensions" do
    require "image_processing/vips"

    input = Tempfile.new([ "rr-001-synthetic", ".png" ], binmode: true)
    input.write(build_synthetic_png(width: 16, height: 16))
    input.flush
    input.rewind

    expect(Marcel::MimeType.for(input)).to eq("image/png")
    source_image = Vips::Image.new_from_file(input.path)
    expect([ source_image.width, source_image.height ]).to eq([ 16, 16 ])

    variation = ActiveStorage::Variation.new(resize_to_limit: [ 8, 8 ], format: :png)
    transformed = false

    variation.transform(input) do |output|
      transformed = true
      expect(File.exist?(output.path)).to be(true)
      expect(File.size(output.path)).to be > 0
      expect(ImageProcessing::Vips.valid_image?(output)).to be(true)
      expect(Marcel::MimeType.for(output)).to eq("image/png")

      variant_image = Vips::Image.new_from_file(output.path)
      expect(variant_image.width).to eq(8)
      expect(variant_image.height).to eq(8)
    end

    expect(transformed).to be(true)
  ensure
    input&.close!
  end

  it "IT-031: enforces secure image_processing 2.3.x, explicit ruby-vips, and clean bundler-audit config" do
    image_processing_spec = Gem.loaded_specs.fetch("image_processing")
    expect(image_processing_spec.version).to be >= Gem::Version.new("2.3.0")
    expect(image_processing_spec.version).to be < Gem::Version.new("2.4.0")

    ruby_vips_spec = Gem.loaded_specs.fetch("ruby-vips")
    expect(ruby_vips_spec.version).to be >= Gem::Version.new("2.0.0")
    expect(ruby_vips_spec.version).to be < Gem::Version.new("3.0.0")

    gemfile_content = Rails.root.join("Gemfile").read
    expect(gemfile_content).to include('gem "image_processing", "~> 2.3.0"')
    expect(gemfile_content).to include('gem "ruby-vips", "~> 2.0"')

    audit_config = YAML.safe_load(Rails.root.join("config/bundler-audit.yml").read)
    expect(audit_config).to eq({ "ignore" => [] })
  end
end
