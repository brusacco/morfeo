namespace :documentation do
  desc 'Generate YARD documentation for application and library Ruby sources'
  task :generate do
    sh 'bundle exec yardoc'
  end

  desc 'Add baseline YARD documentation to Ruby declarations'
  task :annotate do
    ruby 'scripts/document_ruby_yard.rb'
  end
end
