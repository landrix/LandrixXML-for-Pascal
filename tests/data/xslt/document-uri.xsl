<?xml version="1.0" encoding="UTF-8"?>
<!-- document-uri() of a document read with doc(), none of a temporary tree -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:variable name="v"><a/></xsl:variable>
  <xsl:template match="/">
    <out><xsl:value-of select="ends-with(document-uri(doc('_data.xml')), '/_data.xml'), empty(document-uri($v))"/></out>
  </xsl:template>
</xsl:stylesheet>
