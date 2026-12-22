<?xml version="1.0" encoding="UTF-8"?>
<!-- a library package of case package-mode-clash: the public mode c:m -->
<xsl:package name="urn:package-mode-clash-b" package-version="1.0" version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:c="urn:package-mode-clash">
  <xsl:mode name="c:m" visibility="public"/>
  <xsl:template match="doc" mode="c:m">B</xsl:template>
</xsl:package>
