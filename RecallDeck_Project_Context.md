# RecallDeck — Project Context

## Overview

RecallDeck is an Android application for learning Japanese vocabulary through **flashcards** and **spaced repetition**. It is designed for people who want to study and review vocabulary conveniently on a smartphone, including when an internet connection is unavailable.

## Main Components

- **Deck List (Home):** Displays learning decks, card counts, and cards due for review.
- **Study Session:** Presents flashcards, reveals answers, and lets users rate their recall with **Again**, **Hard**, **Good**, or **Easy**.
- **Card Browser:** Allows users to browse, search, create, edit, and delete cards.
- **Statistics:** Shows card counts, review activity, and learning progress.
- **Sidebar:** Provides navigation between Deck List, Card Browser, and Statistics.

## Technology

- **Flutter / Dart:** Android application and user interface.
- **Supabase:** Cloud backend and database.
- **REST API:** Communication between the application and Supabase.
- **SQLite:** Local data storage for offline use.
- **Nix Flakes:** Declarative environment for Flutter, selected development tools, SDK and JDK.
- **Android Studio:** Manages emulator separately from Nix.

## Current Status

The repository contains an initial Flutter scaffold and Nix development setup. RecallDeck's application features are planned but not yet implemented.
