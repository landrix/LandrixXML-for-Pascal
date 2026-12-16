<?xml version="1.0" encoding="UTF-8"?>
<!-- suppress-indentation: an unprefixed name is in the default namespace -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns="urn:q">
  <xsl:output method="xml" indent="yes" suppress-indentation="a"/>
  <xsl:template match="/">
    <r>
      <a><x><y/></x></a>
      <a xmlns=""><x><y/></x></a>
    </r>
  </xsl:template>
</xsl:stylesheet>
