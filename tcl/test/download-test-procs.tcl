ad_library {
  Regression tests for XoWiki download and error responses.
}

aa_register_case -cats {api smoke production_safe} -procs {
  "::xowiki::File instproc www-download"
  "::xowiki::Package instproc error_msg"
  "::xo::Package instproc reply_to_user"
} xowiki_download_response {
  Check conditional downloads and HTML error delivery with an isolated request.
} {
  set child [::xowiki::test::new_download_interp]
  try {
    foreach {label header expected} [list \
      absent "" /test/download.pdf \
      invalid 133013078380000000 /test/download.pdf \
      older [ns_httptime 1798353239] /test/download.pdf \
      equal [ns_httptime 1798353240] "" \
      newer [ns_httptime 1798353241] "" \
    ] {
      interp eval $child [list set ::modified_since $header]
      interp eval $child {set ::context {}; set ::headers {}; set ::response {}}
      aa_equals "$label date: download result" [interp eval $child download] $expected
      if {$expected eq ""} {
        aa_equals "Valid matching date sends 304 without a body" \
          [interp eval $child {reply ""}] {304 application/pdf {}}
      } else {
        aa_equals "$label date: file delivery" \
          [interp eval $child {dict get $::response delivery}] ad_returnfile_background
        aa_equals "$label date: Last-Modified header" \
          [interp eval $child {dict get $::headers Last-Modified}] [ns_httptime 1798353240]
      }
    }

    # Simulate the delivery state left by a failed file download.
    set response [interp eval $child {
      set ::context {}
      set ::response {delivery ad_returnfile_background mime_type application/pdf}
      reply [render_error "Download failed"]
    }]
    aa_equals "Download error is sent as HTML with its error status" \
      $response {500 text/html {<p>Download failed</p>}}
  } finally {
    interp delete $child
  }
}
