<?xml version="1.0" encoding="UTF-8"?>
<!-- the json output method: a node as a string, json-node-output-method="html". -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="json" json-node-output-method="html"/>
  <xsl:template match="/">
    <xsl:map>
      <xsl:map-entry key="'doc'"><p>Some <br/> content</p></xsl:map-entry>
    </xsl:map>
  </xsl:template>
</xsl:stylesheet>
