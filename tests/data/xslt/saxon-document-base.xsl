<?xml version="1.0" encoding="UTF-8"?>
<!-- document() with a second argument whose node has no base URI: the
     empty sequence for the empty sequence -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="t" as="text()"><xsl:text>x</xsl:text></xsl:variable>
    <out><xsl:value-of select="count(document((), $t))"/></out>
  </xsl:template>
</xsl:stylesheet>
