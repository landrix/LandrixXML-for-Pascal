<?xml version="1.0" encoding="UTF-8"?>
<!-- generate-id() in a static expression -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:variable name="d" static="yes" select="parse-xml('&lt;a&gt;&lt;b/&gt;&lt;c/&gt;&lt;/a&gt;')"/>
  <xsl:template match="/">
    <out>
      <xsl:attribute name="empty" use-when="generate-id(()) = ''">yes</xsl:attribute>
      <xsl:attribute name="same" use-when="generate-id($d/a/b) = $d/a/b/generate-id()">yes</xsl:attribute>
      <xsl:attribute name="other" use-when="generate-id($d/a/b) ne generate-id($d/a/c)">yes</xsl:attribute>
    </out>
  </xsl:template>
</xsl:stylesheet>
