#!/usr/bin/env nu

# Focus a workspace by the id that eww-workspaces reports
def main [id: int] {
  ^niri msg action focus-workspace $id
}
