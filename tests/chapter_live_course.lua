-- Sessions, Running things and Agents, in order: a live end-to-end run of the new chapters.
return { load = function() return { require("chapters.04-sessions"), require("chapters.05-running"), require("chapters.09-agents") } end }
