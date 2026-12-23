# frozen_string_literal: true

describe CondaAPI do
  before(:all) do
    stub_conda_requests
    Conda.instance.reload_all
  end

  it "should show HelloWorld" do
    get "/"
    expect(last_response).to be_ok
  end

  it "should get list of packages" do
    get "/packages"
    expect(last_response).to be_ok
    json = JSON.parse(last_response.body)
    expect(json.keys).to include("numpy", "pandas", "biopython")
  end

  it "should get package by name" do
    get "/package/numpy"
    expect(last_response).to be_ok
    json = JSON.parse(last_response.body)
    expect(json["name"]).to eq("numpy")
    expect(json["versions"].length).to be > 0
  end

  it "should 404 on missing package" do
    get "/package/something-fake"
    expect(last_response).to be_not_found
  end

  it "should get packages by channel" do
    get "/Main/"
    expect(last_response).to be_ok
    json = JSON.parse(last_response.body)
    expect(json.keys).to include("numpy", "pandas")
  end

  it "should get specific package from channel" do
    get "/Main/numpy"
    expect(last_response).to be_ok
    json = JSON.parse(last_response.body)
    expect(json["name"]).to eq("numpy")
  end

  it "should get specific package version from channel" do
    get "/Main/numpy/1.24.3"
    expect(last_response).to be_ok
    json = JSON.parse(last_response.body)
    expect(json).to be_an(Array)
  end

  it "serves both archive formats and keeps build metadata together for each version" do
    stub_conda_requests
    url = "https://conda.anaconda.org/conda-forge/linux-64/repodata.json"
    index = json_load_fixture("conda-forge/linux-64/repodata.json")
    record = index["packages"].values.first.merge("version" => "1.26.0")
    index["packages.conda"] = {
      "uv-0.14.0-he663f3b_0.conda" => {
        name: "uv", version: "0.14.0", subdir: "linux-64", build: "he663f3b_0", depends: []
      },
      "numpy-1.26.0-py312_1.conda" => record.merge(
        "build" => "py312_1", "build_number" => 1, "depends" => ["python >=3.12"], "sha256" => "b" * 64
      ),
      "numpy-1.26.0-py311.conda" => record
    }
    stub_request(:get, url).to_return(body: index.to_json)
    Conda.instance.channels.fetch("CondaForge").reload

    get "/CondaForge/"
    packages = JSON.parse(last_response.body)
    expect(packages.fetch("uv").fetch("name")).to eq("uv")
    versions = packages.fetch("numpy").fetch("versions")
    expect(versions.map { |version| version["number"] }).to contain_exactly("1.25.0", "1.26.0")

    get "/CondaForge/numpy/1.26.0"
    expect(JSON.parse(last_response.body)).to contain_exactly(include(
      "artifact" => "numpy-1.26.0-py312_1.conda", "arch" => "linux-64",
      "download_url" => url.sub("repodata.json", "numpy-1.26.0-py312_1.conda"),
      "build" => "py312_1", "build_number" => 1, "sha256" => "b" * 64, "dependencies" => ["python >=3.12"]
    ))
  ensure
    stub_conda_requests
    Conda.instance.channels.fetch("CondaForge").reload
  end
end
