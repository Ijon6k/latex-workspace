# Shortcut harian untuk ./latex.sh & ./diagram.sh
#
# Contoh pemakaian:
#   make                                           # build proyek default (panduan)
#   make PROJECT=laporan                          # build proyek di ./laporan atau projects/laporan
#   make PROJECT=laporan OUT=revisi                # nama file output kustom
#   make PROJECT=laporan OUT=revisi OVERWRITE=1    # timpa file bernama sama
#   make release PROJECT=laporan TAG=v1.0 MSG="Versi 1"
#   make release PROJECT=laporan TAG=v1.0 MSG="Final" PUSH=1
#   make new PROJECT=laporan GIT=1                # bikin proyek baru di projects/laporan (+ git init)
#   make diagrams-setup                            # build image D2 + pull Mermaid CLI
#   make diagrams PROJECT=laporan                 # render semua *.d2 & *.mmd -> images/
#   make diagrams PROJECT=laporan SKETCH=1        # render bergaya sketch / handDrawn
#   make build-all                                 # build semua proyek (root + projects/)
#   make outputs                                   # lihat arsip PDF di folder output/
#   make doctor                                    # cek container engine, TeX Live, D2, Mermaid, Git, gh

PROJECT   ?= panduan
OUT       ?=
OVERWRITE ?= 0
SKETCH    ?= 0
TAG       ?=
MSG       ?=
NOTES     ?=
PUSH      ?= 0
GIT       ?= 0

BUILD_FLAGS := $(if $(OUT),--name "$(OUT)") $(if $(filter 1 true yes,$(OVERWRITE)),--overwrite)
DIAG_FLAGS  := $(if $(filter 1 true yes,$(SKETCH)),--sketch)
REL_FLAGS   := $(if $(MSG),-m "$(MSG)") $(if $(NOTES),-F "$(NOTES)") $(if $(filter 1 true yes,$(PUSH)),--push)
NEW_FLAGS   := $(if $(filter 1 true yes,$(GIT)),--git)

.PHONY: build build-all release watch clean open outputs shell list new pull \
        diagrams-setup diagrams doctor help panduan

build:
	./latex.sh build "$(PROJECT)" $(BUILD_FLAGS)

build-all:
	@for base in . projects; do \
	  [ -d "$$base" ] || continue; \
	  for d in "$$base"/*/; do \
	    [ -f "$${d}main.tex" ] || continue; \
	    p="$$(basename "$$d")"; \
	    ./latex.sh build "$$p" || exit 1; \
	  done; \
	done

release:
	@if [ -z "$(TAG)" ]; then \
	  echo "error: tentukan TAG. contoh: make release PROJECT=laporan TAG=v1.0 MSG=\"Versi 1\""; \
	  exit 1; \
	fi
	./latex.sh release "$(PROJECT)" "$(TAG)" $(REL_FLAGS)

new:
	./latex.sh new "$(PROJECT)" $(NEW_FLAGS)

watch:
	./latex.sh watch "$(PROJECT)"

clean:
	./latex.sh clean "$(PROJECT)"

open:
	./latex.sh open "$(PROJECT)"

outputs:
	./latex.sh outputs

shell:
	./latex.sh shell "$(PROJECT)"

list:
	./latex.sh list

pull:
	./latex.sh pull

diagrams-setup:
	./diagram.sh setup

diagrams:
	./diagram.sh render "$(PROJECT)" $(DIAG_FLAGS)

doctor:
	./latex.sh doctor
	@echo ""
	./diagram.sh doctor

# Target cepat untuk proyek contoh bawaan
panduan:
	./latex.sh build panduan $(BUILD_FLAGS)

help:
	./latex.sh help
	@echo ""
	./diagram.sh help
