# Sample host accounts. The engine uses these existing users through its adapter.
[
  { username: "alice", name: "Alice Rivera", admin: true },
  { username: "bob", name: "Bob Chen", admin: false },
  { username: "carol", name: "Carol Williams", admin: false }
].each do |attributes|
  user = User.find_or_initialize_by(username: attributes[:username])
  user.assign_attributes(name: attributes[:name], admin: attributes[:admin], password: "password")
  user.save!
end

puts "Seeded #{User.count} host users. Password for each demo account: password"
