<?xml version="1.0" encoding="UTF-8"?>
<!-- document() with a second argument whose node has no base URI: an
     absolute URI needs no base, so the document is looked for (and is
     not there) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="t" as="text()"><xsl:text>x</xsl:text></xsl:variable>
    <out><xsl:value-of select="count(document('file:///nowhere/landrix-missing.xml', $t))"/></out>
  </xsl:template>
</xsl:stylesheet>
