<?xml version="1.0" encoding="UTF-8"?>
<!-- suppress-indentation: the union of every xsl:output, names with prefix, default namespace and EQName -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:q="urn:q">
  <xsl:output method="xml" indent="yes" suppress-indentation="a"/>
  <xsl:output suppress-indentation="q:b Q{urn:z}c"/>
  <xsl:template match="/">
    <r>
      <a><x><y/></x><x/></a>
      <q:b><x><y/></x></q:b>
      <c xmlns="urn:z"><x><y/></x></c>
      <c><x><y/></x></c>
      <d xmlns="urn:q"><b><x/></b></d>
      <e><a><x/><xsl:comment>c</xsl:comment><xsl:processing-instruction name="p">x</xsl:processing-instruction><x/></a></e>
    </r>
  </xsl:template>
</xsl:stylesheet>
