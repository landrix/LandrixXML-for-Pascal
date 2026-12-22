<?xml version="1.0" encoding="UTF-8"?>
<!-- two used packages that both give the public mode c:m: XTSE3050
     (XSLT 3.0 3.5.4, homonymous components accepted with a visibility
     other than hidden); Saxon applies the mode of the first
     xsl:use-package (output A) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:c="urn:package-mode-clash">
  <xsl:output method="text"/>
  <xsl:use-package name="urn:package-mode-clash-a"/>
  <xsl:use-package name="urn:package-mode-clash-b"/>
  <xsl:template match="/">
    <xsl:apply-templates select="doc" mode="c:m"/>
  </xsl:template>
</xsl:stylesheet>
