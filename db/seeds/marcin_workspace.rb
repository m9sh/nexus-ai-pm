seed = WorkspaceSeeds::MarcinWorkspaceSeeder.call

workspace = seed.workspace
puts "Seeded #{workspace.name} (#{workspace.slug})"
puts "Owner: #{seed.user.email}"
puts "Projects: #{workspace.projects.where(key: WorkspaceSeeds::MarcinWorkspaceSeeder::PROJECTS.map { |project| project.fetch(:key) }).count}"
puts "Issues: #{workspace.issues.where(identifier: WorkspaceSeeds::MarcinWorkspaceSeeder::ISSUES.map { |issue| issue.fetch(:identifier) }).count}"
