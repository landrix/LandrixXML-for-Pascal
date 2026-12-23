<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:namespace: a computed URI of white space only writes no namespace node -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <a><xsl:namespace name="p" select="string-join((' ', ' '), '')"/></a>
      <b><xsl:namespace name="p"><xsl:value-of select="concat(' ', '')"/></xsl:namespace></b>
    </out>
  </xsl:template>
</xsl:stylesheet>
