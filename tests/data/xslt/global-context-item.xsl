<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:global-context-item (XSLT 3.0) with a required type the source
     document matches: the global variables see it -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:global-context-item as="document-node(element(doc))" use="required"/>
  <xsl:variable name="name" select="name(/*)"/>
  <xsl:template match="/">
    <out><xsl:value-of select="$name"/></out>
  </xsl:template>
</xsl:stylesheet>
