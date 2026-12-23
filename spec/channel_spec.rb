# frozen_string_literal: true

describe Channel do
  before do
    stub_conda_requests
  end

  describe "#initialize" do
    it "loads packages from remote" do
      channel = Channel.new("main", "repo.anaconda.com/pkgs")
      expect(channel.packages.keys).to include("numpy", "pandas")
    end
  end

  describe "#reload" do
    it "keeps the existing archive for versions available in both formats" do
      index = json_load_fixture("conda-forge/linux-64/repodata.json")
      record = index.fetch("packages").values.first
      index["packages.conda"] = {
        "numpy-1.25.0-py311.conda" => record.merge("sha256" => "a" * 64)
      }
      index["packages"]["numpy-1.24.0-py311.tar.bz2"] = record.merge("version" => "1.24.0")
      data = json_load_fixture("conda-forge/channeldata.json")
      data["packages"]["numpy"]["source_url"] = "https://github.com/numpy/numpy/archive/v1.25.0.tar.gz"
      stub_request(:get, "https://conda.anaconda.org/conda-forge/channeldata.json").to_return(body: data.to_json)
      stub_request(:get, "https://conda.anaconda.org/conda-forge/linux-64/repodata.json").to_return(body: index.to_json)

      channel = Channel.new("conda-forge", "conda.anaconda.org")
      expect(channel.package_version("numpy", "1.25.0").first[:artifact]).to eq("numpy-1.25.0-py311.tar.bz2")
      expect(channel.package_version("numpy", "1.24.0").first[:artifact]).to eq("numpy-1.24.0-py311.tar.bz2")
      expect(channel.packages["numpy"][:source_urls]).to eq([data["packages"]["numpy"]["source_url"]])
    end

    it "refreshes packages" do
      channel = Channel.new("conda-forge", "conda.anaconda.org")
      initial_timestamp = channel.timestamp
      sleep 0.01
      channel.reload
      expect(channel.timestamp).to be > initial_timestamp
    end
  end

  describe "#only_one_version_packages" do
    it "removes duplicate versions" do
      channel = Channel.new("main", "repo.anaconda.com/pkgs")
      packages = channel.only_one_version_packages

      packages.each_value do |package|
        version_numbers = package[:versions].map { |v| v[:number] }
        expect(version_numbers).to eq(version_numbers.uniq)
      end
    end

    it "caches deduplicated results" do
      channel = Channel.new("main", "repo.anaconda.com/pkgs")
      result1 = channel.only_one_version_packages
      result2 = channel.only_one_version_packages
      expect(result1.object_id).to eq(result2.object_id)
    end
  end

  describe "#package_version" do
    it "returns specific version" do
      channel = Channel.new("main", "repo.anaconda.com/pkgs")
      versions = channel.package_version("numpy", "1.24.3")
      expect(versions).to be_an(Array)
      expect(versions.first[:number]).to eq("1.24.3")
    end

    it "raises NotFound for missing package" do
      channel = Channel.new("main", "repo.anaconda.com/pkgs")
      expect { channel.package_version("nonexistent", "1.0") }.to raise_error(Sinatra::NotFound)
    end
  end
end
