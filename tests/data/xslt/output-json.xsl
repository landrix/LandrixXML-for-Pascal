<?xml version="1.0" encoding="UTF-8"?>
<!-- the json output method (XSLT 3.0): the raw result serialized, an array of maps. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="json" indent="no"/>
  <xsl:template match="/">
    <xsl:sequence select="array { for $i in 1 to 3 return map { 'n': $i } }"/>
  </xsl:template>
</xsl:stylesheet>
