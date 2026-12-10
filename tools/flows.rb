require 'json'
require 'woods/flow_assembler'
require 'woods/dependency_graph'
out = {}
base = ARGV[0]
%w[gen-1 gen-3].each do |gen|
  dir = File.join(base, 'payloads', gen)
  graph = Woods::DependencyGraph.from_h(JSON.parse(File.read(File.join(dir, 'dependency_graph.json'))))
  asm = Woods::FlowAssembler.new(graph: graph, extracted_dir: dir)
  entries = []
  Dir[File.join(dir, 'controllers', '*.json')].each do |f|
    u = JSON.parse(File.read(f)); next unless u.is_a?(Hash)
    (u.dig('metadata', 'actions') || []).each { |a| entries << "#{u['identifier']}##{a}" }
  end
  Dir[File.join(dir, 'jobs', '*.json')].each do |f|
    u = JSON.parse(File.read(f)); next unless u.is_a?(Hash); entries << "#{u['identifier']}#perform"
  end
  out[gen] = {}
  entries.each do |e|
    begin
      out[gen][e] = asm.assemble(e, max_depth: 6).to_h
    rescue => ex
      out[gen][e] = { error: ex.message }
    end
  end
end
File.write(ARGV[1], JSON.generate(out))
puts out.transform_values(&:size)
