# RecallDeck — Project Context

## Overview

RecallDeck is an Android application for learning Japanese vocabulary through **flashcards** and **spaced repetition**. It is designed for people who want to study and review vocabulary conveniently on a smartphone, including when an internet connection is unavailable.

## Main Components

- **Deck List (Home):** Displays learning decks, card counts, and cards due for review.
- **Study Session:** Presents flashcards, reveals answers, and lets users rate their recall with **Again**, **Hard**, **Good**, or **Easy**.
- **Card Browser:** Allows users to browse, search, create, edit, and delete cards.
- **Statistics:** Shows card counts, review activity, and learning progress.
- **Download Decks:** Lets users browse and download new decks from the online catalog into local storage.
- **Sidebar:** Provides navigation between Deck List, Card Browser, Statistics, and Download Decks.

## Technology

- **Flutter / Dart:** Android application and user interface.
- **SQLite:** Local data storage for all user decks, cards, and review history so the app works fully offline.
- **Supabase:** Online read-only deck catalog backend (tables exposed as JSON).
- **REST API:** Communication between the application and Supabase when browsing or downloading new decks.
- **Android Studio:** Provides Android SDK, JDK, and emulator.

## Current Status

The repository contains an initial Flutter scaffold. RecallDeck's application features are planned and in progress.
